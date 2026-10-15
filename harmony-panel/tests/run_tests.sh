#!/usr/bin/env bash
# Tiered test runner for the Harmony panel, components and dmenu suites.
#
#   bash harmony-panel/tests/run_tests.sh [fast|slow|gates|all|lint]
#
#   fast    lint, then every test file that tiers.txt does not list (default)
#   slow    the test files listed in tiers.txt
#   gates   the check_*_panel.sh panel gates; they re-run files that fast and slow cover
#   lint    qmllint over the panel and dmenu QML, plus the Bluetooth qmlformat diff
#   all     fast, slow and gates
#
# Every test file runs in its own process, one at a time, under the isolation wrapper
# (no Wayland, Hyprland or HARMONY_* variables) with /usr/bin ahead of the mise shims.
# Failing test names are compared with known-red.txt. The exit status is non-zero only
# for names that file does not list (NEW RED); listed names that pass again are printed
# as NOW GREEN so their lines can be removed.
#
# RUN_TESTS_TIMEOUT   seconds allowed per file (default 300)
# RUN_TESTS_LOG_DIR   keep every log in this directory (default: a /tmp directory that
#                     keeps only the logs of failing files)

set -uo pipefail

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
PANEL_DIR=$(dirname "$TESTS_DIR")
ROOT_DIR=$(dirname "$PANEL_DIR")
TIERS_FILE=$TESTS_DIR/tiers.txt
KNOWN_RED_FILE=$TESTS_DIR/known-red.txt
QT_BIN=/usr/lib/qt6/bin
QT_IMPORTS=/usr/lib/qt6/qml
UNIT_TIMEOUT=${RUN_TESTS_TIMEOUT:-300}

QML_ENV=(QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl)
QML_SOFTWARE_ENV=(QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software)

# Same list as check_bluetooth_panel.sh, the only place a qmlformat diff runs.
FORMAT_CHECKED=(
    BluetoothMenu.qml WirelessControls.qml WirelessEntry.qml
    tests/BluetoothPanelFixture.qml tests/BluetoothPanelPreview.qml tests/tst_BluetoothPanel.qml
)

usage() {
    cat <<'EOF'
usage: bash tests/run_tests.sh [fast|slow|gates|all|lint]

  fast   lint, then every test file that tiers.txt does not list (default)
  slow   the test files listed in tiers.txt
  gates  the check_*_panel.sh panel gates (they re-run files that fast and slow cover)
  lint   qmllint over the panel and dmenu QML, plus the Bluetooth qmlformat diff
  all    fast, slow and gates

Prints NEW RED for failing tests that tests/known-red.txt does not list (exit status 1)
and NOW GREEN for listed tests that pass.
EOF
}

# --- Log parsing -----------------------------------------------------------------

csort() { LC_ALL=C sort -u; }

# A log without the part unittest prints for failures. Tests that run qmltestrunner
# embed its output in their assertion messages, which must not read as QML results.
outside_unittest_report() {
    awk '
        /^={30,}$/ { skip = 1 }
        /^Ran [0-9]+ tests? in / { skip = 0 }
        !skip { print }
    ' "$1"
}

# Failing test functions in qmltestrunner output. A failing row of a data-driven test
# counts as a failure of the function: Suite::test(row) is reported as Suite::test.
qml_failed_names() {
    outside_unittest_report "$1" | awk '/^(FAIL!|XPASS) *: qmltestrunner::/ {
        name = $0
        sub(/^[A-Z!]+ *: qmltestrunner::/, "", name)
        sub(/\(.*$/, "", name)
        print name
    }'
}

qml_passed_names() {
    outside_unittest_report "$1" | awk '/^PASS *: qmltestrunner::/ {
        name = $0
        sub(/^PASS *: qmltestrunner::/, "", name)
        sub(/\(.*$/, "", name)
        print name
    }'
}

# Failing test ids (module.Class.test) from the FAIL and ERROR headers unittest prints
# at the end of a run, one header per failing subtest.
py_failed_names() {
    awk '/^(FAIL|ERROR): [^ ]+ \([A-Za-z0-9_.]+\)/ {
        name = $0
        sub(/^[A-Z]+: [^ ]+ \(/, "", name)
        sub(/\).*$/, "", name)
        print name
    }' "$1"
}

py_skipped_names() {
    awk '/^[^ ]+ \([A-Za-z0-9_.]+\) \.\.\. skipped / {
        name = $0
        sub(/^[^ ]+ \(/, "", name)
        sub(/\).*$/, "", name)
        print name
    }' "$1"
}

# One name per qmllint warning or error, without line numbers so edits above it do not
# rename it, and one per file that qmlformat would change.
lint_failed_names() {
    awk '/^(Warning|Error): / {
        rest = $0
        sub(/^[A-Za-z]+: /, "", rest)
        file = rest
        sub(/:[0-9]+:[0-9]+: .*$/, "", file)
        message = rest
        sub(/^[^ ]*:[0-9]+:[0-9]+: /, "", message)
        print "lint:" file ": " message
    }
    /^qmlformat: .* is not formatted$/ {
        file = $0
        sub(/^qmlformat: /, "", file)
        sub(/ is not formatted$/, "", file)
        print "lint:qmlformat:" file
    }' "$1"
}

# Test names a file defines, read from its source. Used for files that fail to load and
# for Python files, whose passing tests unittest does not list. The QML suite name is
# the TestCase's own name property, one level in from the TestCase line.
qml_static_names() {
    awk '
        /^[[:space:]]*TestCase[[:space:]]*\{/ && !found {
            match($0, /^[[:space:]]*/)
            indent = RLENGTH + 4
            found = 1
            next
        }
        found && suite == "" && /^[[:space:]]*name:[[:space:]]*"/ {
            match($0, /^[[:space:]]*/)
            if (RLENGTH == indent) {
                suite = $0
                sub(/^[^"]*"/, "", suite)
                sub(/".*$/, "", suite)
            }
        }
        found && /^[[:space:]]*function[[:space:]]+test_[A-Za-z0-9_]*[[:space:]]*\(/ {
            name = $0
            sub(/^[[:space:]]*function[[:space:]]+/, "", name)
            sub(/[[:space:]]*\(.*$/, "", name)
            if (name !~ /_data$/) tests[++count] = name
        }
        END { if (suite != "") for (i = 1; i <= count; i++) print suite "::" tests[i] }
    ' "$ROOT_DIR/$1"
}

py_static_names() {
    python3 -c '
import ast, pathlib, sys
path = pathlib.Path(sys.argv[1])
for node in ast.parse(path.read_text()).body:
    if isinstance(node, ast.ClassDef):
        for item in node.body:
            if isinstance(item, (ast.FunctionDef, ast.AsyncFunctionDef)) and item.name.startswith("test"):
                print(f"{path.stem}.{node.name}.{item.name}")
' "$ROOT_DIR/$1"
}

static_names() {
    case $1 in
        *.qml) qml_static_names "$1" ;;
        *.py) py_static_names "$1" ;;
    esac
}

# Failing names of a test log by the parsers that apply to the suite: qmltestrunner
# output for QML files, unittest output for Python files, both for the gate scripts.
failed_names() {
    case $1 in
        qml-*) qml_failed_names "$2" ;;
        py-*) py_failed_names "$2" ;;
        *)
            qml_failed_names "$2"
            py_failed_names "$2"
            ;;
    esac
}

# The failing-test count a log declares must equal the failing names found in it, or the
# parser is missing something.
counts_consistent() {
    local suite=$1 log=$2 qml_rows qml_declared py_rows py_declared
    if [[ $suite != py-* ]]; then
        qml_rows=$(qml_failed_names "$log" | wc -l)
        qml_declared=$(outside_unittest_report "$log" | awk '/^Totals:/ { n += $4 } END { print n + 0 }')
        ((qml_rows == qml_declared)) || return 1
    fi
    if [[ $suite != qml-* ]]; then
        py_rows=$(py_failed_names "$log" | wc -l)
        py_declared=$(sed -n -E 's/^FAILED \((.*)\)$/\1/p' "$log" | awk -F'[=, ]+' '
            { for (i = 1; i < NF; i++) if ($i == "failures" || $i == "errors") n += $(i + 1) }
            END { print n + 0 }')
        ((py_rows == py_declared)) || return 1
    fi
    return 0
}

# --- Tiers -----------------------------------------------------------------------

# Entries of a list file: comments (# to end of line) and blank lines removed.
list_entries() {
    sed -e 's/[[:space:]]*#.*$//' -e 's/^[[:space:]]*//' -e '/^$/d' "$1"
}

# Known-red names. Only whole-line comments are skipped, so a name may contain '#'.
known_red_entries() {
    sed -e '/^[[:space:]]*#/d' -e 's/[[:space:]]*$//' -e '/^$/d' "$1"
}

all_test_files() {
    (
        cd "$ROOT_DIR" || exit 1
        shopt -s nullglob
        printf '%s\n' harmony-panel/tests/tst_*.qml components/tests/tst_*.qml dmenu/tests/tst_*.qml \
            harmony-panel/tests/test_*.py dmenu/tests/test_*.py
    )
}

suite_of() {
    case $1 in
        harmony-panel/tests/tst_*.qml) echo qml-panel ;;
        components/tests/tst_*.qml) echo qml-components ;;
        dmenu/tests/tst_*.qml) echo qml-dmenu ;;
        harmony-panel/tests/test_*.py) echo py-panel ;;
        dmenu/tests/test_*.py) echo py-dmenu ;;
    esac
}

# Tests selected by a tier: slow is the tiers.txt entries, fast is everything else.
tier_files() {
    local tier=$1 all=$STATE_DIR/all-files slow=$STATE_DIR/slow-files
    all_test_files >"$all"
    list_entries "$TIERS_FILE" >"$slow"
    if grep -x -F -v -f "$all" "$slow" | grep -q .; then
        echo "run_tests.sh: tiers.txt lists files that are not tests:" >&2
        grep -x -F -v -f "$all" "$slow" >&2
        return 1
    fi
    if [[ $tier == slow ]]; then
        grep -x -F -f "$slow" "$all"
    else
        grep -x -F -v -f "$slow" "$all"
    fi
}

plan_tests() {
    local rel files
    files=$(tier_files "$1") || return 1
    while IFS= read -r rel; do
        [[ -n $rel ]] && PLAN+=("$(suite_of "$rel")|$rel")
    done <<<"$files"
    return 0
}

plan_lint() {
    PLAN+=("lint-panel|lint:panel" "lint-dmenu|lint:dmenu" "lint-format|lint:format")
}

plan_gates() {
    local path
    for path in "$PANEL_DIR"/tests/check_*_panel.sh; do
        [[ -e $path ]] && PLAN+=("gate|harmony-panel/tests/${path##*/}")
    done
    return 0
}

# --- Running ---------------------------------------------------------------------

# The tests start under `env` with the desktop session variables removed. The signals are
# reset because a command that a non-interactive shell starts in the background ignores
# SIGINT and SIGQUIT (nohup adds SIGHUP), and tests that signal their own children expect
# the defaults.
build_isolation() {
    ISOLATION=(env "--default-signal=INT,QUIT,HUP" -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE)
    local name
    while IFS= read -r name; do
        ISOLATION+=(-u "$name")
    done < <(compgen -e | grep '^HARMONY_' || true)
}

preflight() {
    local path
    for path in "$QT_BIN/qmltestrunner" "$QT_BIN/qmllint" "$QT_BIN/qmlformat" \
        /usr/bin/python3 /usr/bin/dbus-run-session /usr/bin/timeout; do
        if [[ ! -x $path ]]; then
            echo "run_tests.sh: $path is missing" >&2
            return 1
        fi
    done
    for path in "$TIERS_FILE" "$KNOWN_RED_FILE"; do
        if [[ ! -r $path ]]; then
            echo "run_tests.sh: cannot read $path" >&2
            return 1
        fi
    done
    if [[ ! $UNIT_TIMEOUT =~ ^[0-9]+$ ]]; then
        echo "run_tests.sh: RUN_TESTS_TIMEOUT must be a number of seconds" >&2
        return 1
    fi
    # Several tests create their scratch directories under this fixed path.
    mkdir -p /tmp/opencode || return 1
    # The mise python3 shim costs 0.14 s per launch, and under the replaced HOME that
    # some tests use it has no version to run.
    PATH=/usr/bin:$PATH
    export PATH
}

# Sets UNIT_ID (the name a failing unit without test names is reported under), UNIT_CWD
# and UNIT_CMD for a plan entry.
unit_command() {
    local suite=$1 rel=$2 base=${2##*/}
    local -a files
    UNIT_ID=$rel
    case $suite in
        qml-panel | qml-components | qml-dmenu)
            UNIT_CWD=$ROOT_DIR/${rel%%/*}
            if [[ $suite == qml-dmenu ]]; then
                UNIT_CMD=("${QML_SOFTWARE_ENV[@]}")
            else
                UNIT_CMD=("${QML_ENV[@]}")
            fi
            if [[ $rel == harmony-panel/tests/tst_TrayItemIcon.qml ]]; then
                # This fixture checks the logical-DPR contract in its QML source.
                UNIT_CMD+=(QML_XHR_ALLOW_FILE_READ=1)
            fi
            UNIT_CMD+=("$QT_BIN/qmltestrunner" -input "tests/$base")
            ;;
        py-panel | py-dmenu)
            UNIT_CWD=$ROOT_DIR/${rel%%/*}
            UNIT_CMD=(PYTHONDONTWRITEBYTECODE=1 dbus-run-session -- python3 -m unittest discover
                -s tests -p "$base" -v)
            ;;
        gate)
            UNIT_CWD=$PANEL_DIR
            UNIT_CMD=(bash "tests/$base")
            UNIT_ID=gate:${base#check_}
            UNIT_ID=${UNIT_ID%_panel.sh}
            ;;
        lint-panel)
            # The README lint line, plus the one file only check_battery_panel.sh lints.
            # Explicit type input preserves PopupStyle's singleton declaration on Qt 6.12.
            mapfile -t files < <(cd "$PANEL_DIR" && printf '%s\n' *.qml components/*.qml tests/*.qml \
                components/tests/*.qml)
            UNIT_CWD=$PANEL_DIR
            UNIT_CMD=(python3 -B "$TESTS_DIR/qmllint.py" -W 0 -I "$QT_IMPORTS" -i components/qmldir "${files[@]}" BatteryPresentation.js)
            ;;
        lint-dmenu)
            UNIT_CWD=$ROOT_DIR/dmenu
            UNIT_CMD=(python3 -B "$TESTS_DIR/qmllint.py" -W 0 -I "$QT_IMPORTS" WheelTrace.qml PickerStyle.qml
                ListEdgeFade.qml TouchpadScrollController.qml Picker.qml PickerSurface.qml
                LauncherSurface.qml shell.qml Launcher.qml LauncherState.qml QueryProvider.qml
                FileSearch.qml CalculatorSearch.qml)
            ;;
        lint-format)
            UNIT_CWD=$PANEL_DIR
            # shellcheck disable=SC2016  # the loop is meant to expand in the child shell
            UNIT_CMD=(bash -c '
                qmlformat=$1
                shift
                status=0
                for file in "$@"; do
                    if ! "$qmlformat" "$file" | diff -u "$file" -; then
                        echo "qmlformat: $file is not formatted"
                        status=1
                    fi
                done
                exit "$status"' qmlformat "$QT_BIN/qmlformat" "${FORMAT_CHECKED[@]}")
            ;;
    esac
}

# Runs UNIT_CMD in UNIT_CWD under the time limit and isolation wrapper, with output in
# the log named by $1. Sets RC and ELAPSED_MS. The command runs in the background so a
# signal reaches the interrupt handler instead of waiting for the test to finish.
execute() {
    local log=$1 start
    start=$((${EPOCHREALTIME/[.,]/} / 1000))
    (cd "$UNIT_CWD" && exec timeout --kill-after=10 "$UNIT_TIMEOUT" "${ISOLATION[@]}" "${UNIT_CMD[@]}") \
        </dev/null >"$log" 2>&1 &
    CHILD=$!
    wait "$CHILD"
    RC=$?
    CHILD=
    ELAPSED_MS=$((${EPOCHREALTIME/[.,]/} / 1000 - start))
}

# Sets UNIT_NAMES to the failing names of a finished test unit, and UNIT_NOTE when they
# are not the usual per-test ones. A file that fails to load counts as every test it
# defines, or as its path when none can be listed.
test_unit_names() {
    local suite=$1 rel=$2 log=$3 rc=$4 name loaded=0
    local -a raw=() defined=()
    UNIT_NAMES=()
    UNIT_NOTE=
    if ((rc == 0)); then
        case $suite in
            qml-*) grep -q '^Totals:' "$log" || UNIT_NAMES=("$UNIT_ID") ;;
            py-*) grep -q '^OK' "$log" || UNIT_NAMES=("$UNIT_ID") ;;
        esac
        if ((${#UNIT_NAMES[@]})); then
            UNIT_NOTE="no test summary in the output"
        fi
        return
    fi
    mapfile -t raw < <(failed_names "$suite" "$log" | csort)
    for name in "${raw[@]}"; do
        if [[ $suite != gate && ($name == *::compile || $name == unittest.loader._FailedTest.*) ]]; then
            ((loaded)) && continue
            loaded=1
            mapfile -t defined < <(static_names "$rel" | csort)
            if ((${#defined[@]})); then
                UNIT_NAMES+=("${defined[@]}")
            else
                UNIT_NAMES+=("$UNIT_ID")
            fi
            UNIT_NOTE="file failed to load"
        else
            UNIT_NAMES+=("$name")
        fi
    done
    if ((${#UNIT_NAMES[@]} == 0)); then
        UNIT_NAMES=("$UNIT_ID")
        UNIT_NOTE="exit status $rc with no failing test names"
    elif ! counts_consistent "$suite" "$log"; then
        UNIT_NAMES+=("$UNIT_ID")
        UNIT_NOTE="failure count does not match the test summary"
    fi
}

lint_unit_names() {
    local log=$1 rc=$2
    UNIT_NOTE=
    mapfile -t UNIT_NAMES < <(lint_failed_names "$log" | csort)
    if ((rc != 0 && ${#UNIT_NAMES[@]} == 0)); then
        UNIT_NAMES=("$UNIT_ID")
        UNIT_NOTE="exit status $rc with no warnings parsed"
    fi
}

# Classifies a finished unit (UNIT_STATE: ok, red, NEW or TIMEOUT) and records its names
# for the final comparison.
evaluate() {
    local suite=$1 rel=$2 log=$3 rc=$4
    UNIT_NAMES=()
    UNIT_NOTE=
    UNIT_NEW=0
    # timeout exits 124, or 137 once it had to kill; a test that kills itself also exits 137.
    if ((rc == 124 || rc == 137)) && ((ELAPSED_MS >= UNIT_TIMEOUT * 1000)); then
        UNIT_NAMES=("$UNIT_ID")
        UNIT_NOTE="timed out after ${UNIT_TIMEOUT}s"
        UNIT_STATE=TIMEOUT
    else
        case $suite in
            lint-*) lint_unit_names "$log" "$rc" ;;
            *) test_unit_names "$suite" "$rel" "$log" "$rc" ;;
        esac
        UNIT_STATE=ok
        ((${#UNIT_NAMES[@]})) && UNIT_STATE=red
    fi
    if ((${#UNIT_NAMES[@]})); then
        printf '%s\n' "${UNIT_NAMES[@]}" >>"$FAILED_FILE"
        UNIT_NEW=$(printf '%s\n' "${UNIT_NAMES[@]}" | grep -c -x -v -F -f "$KNOWN_FILE")
        if ((UNIT_NEW > 0)) && [[ $UNIT_STATE == red ]]; then
            UNIT_STATE=NEW
        fi
    fi

    # Names seen passing, for NOW GREEN. unittest does not list passing tests, so a
    # Python file that ran to its summary counts as every test it defines; that only
    # matters for a file that has known-red tests. A gate runs only some rows of a test,
    # so it cannot show that a test function is green.
    case $suite in
        qml-*) qml_passed_names "$log" >>"$PASSED_FILE" ;;
        py-*)
            if grep -q "^$(basename "$rel" .py)\\." "$KNOWN_FILE" && grep -q '^Ran [0-9]* test' "$log"; then
                static_names "$rel" >>"$PASSED_FILE"
                py_skipped_names "$log" >>"$SKIPPED_FILE"
            fi
            ;;
        lint-*) echo ran >>"$LINT_RAN_FILE" ;;
    esac
    ((rc == 0)) && echo "$UNIT_ID" >>"$PASSED_FILE"
    return 0
}

format_seconds() { printf '%d.%d' $(($1 / 1000)) $(($1 % 1000 / 100)); }

run_unit() {
    local entry=$1 index=$2 total=$3 suite rel log detail=
    suite=${entry%%|*}
    rel=${entry#*|}
    unit_command "$suite" "$rel"
    log=$LOG_DIR/${suite}_${rel##*/}
    log=${log//:/_}.log
    execute "$log"
    evaluate "$suite" "$rel" "$log" "$RC"

    if [[ -z ${SUITE_MS[$suite]:-} ]]; then
        SUITE_ORDER+=("$suite")
    fi
    SUITE_MS[$suite]=$((${SUITE_MS[$suite]:-0} + ELAPSED_MS))
    TOTAL_FILE_MS=$((TOTAL_FILE_MS + ELAPSED_MS))

    case $UNIT_STATE in
        red | NEW)
            detail="  ${#UNIT_NAMES[@]} failing, $UNIT_NEW new"
            [[ -n $UNIT_NOTE ]] && detail+=" ($UNIT_NOTE)"
            ;;
        TIMEOUT) detail="  $UNIT_NOTE" ;;
    esac
    if [[ $UNIT_STATE == ok ]]; then
        [[ -z $KEEP_LOGS ]] && rm -f "$log"
    else
        detail+="  log: $log"
    fi
    printf '[%*d/%d] %-7s %6ss  %-14s %s%s\n' "${#total}" "$index" "$total" "$UNIT_STATE" \
        "$(format_seconds "$ELAPSED_MS")" "$suite" "$rel" "$detail"
}

# --- Report ----------------------------------------------------------------------

# Prints the totals and the NEW RED and NOW GREEN lines; returns 1 when there is any NEW RED.
report() {
    local failed=$STATE_DIR/failed.sorted passed=$STATE_DIR/passed.sorted
    local skipped=$STATE_DIR/skipped.sorted known=$KNOWN_FILE
    local new green name suite failing_count new_count green_count times=

    csort <"$FAILED_FILE" >"$failed"
    csort <"$SKIPPED_FILE" >"$skipped"
    # A known lint warning that no longer shows up counts as passing once lint has run.
    if [[ -s $LINT_RAN_FILE ]]; then
        grep '^lint:' "$known" >>"$PASSED_FILE"
    fi
    csort <"$PASSED_FILE" >"$passed"

    new=$(LC_ALL=C comm -23 "$failed" "$known")
    green=$(LC_ALL=C comm -12 "$known" "$passed" | LC_ALL=C comm -23 - "$failed" | LC_ALL=C comm -23 - "$skipped")
    failing_count=$(wc -l <"$failed")
    new_count=$(grep -c . <<<"$new")
    green_count=$(grep -c . <<<"$green")

    for suite in "${SUITE_ORDER[@]}"; do
        times+="$suite $(format_seconds "${SUITE_MS[$suite]}")s, "
    done
    echo
    echo "time: ${times%, }"
    printf 'total %ss, files %ss' "$(format_seconds $((RUN_END_MS - RUN_START_MS)))" \
        "$(format_seconds "$TOTAL_FILE_MS")"
    # Logs of passing files are removed, so there may be none to point to.
    if compgen -G "$LOG_DIR/*" >/dev/null; then
        printf ', logs: %s' "$LOG_DIR"
    fi
    echo
    printf 'failing names: %d (%d known red, %d NEW RED), NOW GREEN: %d\n' "$failing_count" \
        $((failing_count - new_count)) "$new_count" "$green_count"
    while IFS= read -r name; do
        [[ -n $name ]] && printf 'NOW GREEN (remove from known-red.txt): %s\n' "$name"
    done <<<"$green"
    while IFS= read -r name; do
        [[ -n $name ]] && printf 'NEW RED: %s\n' "$name"
    done <<<"$new"
    ((new_count == 0))
}

# --- Main ------------------------------------------------------------------------

cleanup() {
    [[ -n ${STATE_DIR:-} ]] && rm -rf "$STATE_DIR"
    # Drop an empty default log directory; a chosen one, or one holding logs, stays.
    [[ -z ${KEEP_LOGS:-} && -n ${LOG_DIR:-} ]] && rmdir "$LOG_DIR" 2>/dev/null
    return 0
}

interrupted() {
    trap - INT TERM
    if [[ -n ${CHILD:-} ]]; then
        kill -TERM "$CHILD" 2>/dev/null
        wait "$CHILD" 2>/dev/null
    fi
    echo "run_tests.sh: interrupted" >&2
    exit 130
}

# Creates the run state: scratch files, the log directory and the signal handlers.
start_run() {
    STATE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/harmony-tests-state.XXXXXX") || return 1
    trap cleanup EXIT
    trap interrupted INT TERM
    if [[ -n ${RUN_TESTS_LOG_DIR:-} ]]; then
        LOG_DIR=$RUN_TESTS_LOG_DIR
        KEEP_LOGS=1
        mkdir -p "$LOG_DIR" || return 1
    else
        LOG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/harmony-tests.XXXXXX") || return 1
        KEEP_LOGS=
    fi
    FAILED_FILE=$STATE_DIR/failed
    PASSED_FILE=$STATE_DIR/passed
    SKIPPED_FILE=$STATE_DIR/skipped
    LINT_RAN_FILE=$STATE_DIR/lint-ran
    KNOWN_FILE=$STATE_DIR/known
    touch "$FAILED_FILE" "$PASSED_FILE" "$SKIPPED_FILE" "$LINT_RAN_FILE"
    known_red_entries "$KNOWN_RED_FILE" | csort >"$KNOWN_FILE"
    declare -gA SUITE_MS=()
    SUITE_ORDER=()
    TOTAL_FILE_MS=0
    CHILD=
    PLAN=()
}

run_plan() {
    local index=0 entry
    RUN_START_MS=$((${EPOCHREALTIME/[.,]/} / 1000))
    for entry in "${PLAN[@]}"; do
        index=$((index + 1))
        run_unit "$entry" "$index" "${#PLAN[@]}"
    done
    RUN_END_MS=$((${EPOCHREALTIME/[.,]/} / 1000))
}

main() {
    local command=${1:-fast}
    case $command in
        fast | slow | gates | all | lint) ;;
        -h | --help | help)
            usage
            return 0
            ;;
        *)
            usage >&2
            return 2
            ;;
    esac

    preflight || return 2
    build_isolation
    start_run || return 2
    case $command in
        fast) plan_lint && plan_tests fast ;;
        slow) plan_tests slow ;;
        gates) plan_gates ;;
        lint) plan_lint ;;
        all) plan_lint && plan_tests fast && plan_tests slow && plan_gates ;;
    esac || return 2

    printf 'run_tests.sh %s: %d units, %s (%s), %d known-red names\n' "$command" "${#PLAN[@]}" \
        "$(command -v python3)" "$(python3 -V 2>&1)" "$(wc -l <"$KNOWN_FILE")"
    run_plan
    report
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
