#!/usr/bin/env bash
# Tiered test runner for the Harmony panel, components and dmenu suites.
#
#   bash harmony-panel/tests/run_tests.sh [fast|slow|gates|all|lint]
#   bash harmony-panel/tests/run_tests.sh group <name>... [fast|slow|all]
#   bash harmony-panel/tests/run_tests.sh groups
#   bash harmony-panel/tests/run_tests.sh profile [<group>|<test file>]...
#
#   fast    lint, then every test that tiers.txt does not list (default)
#   slow    the tests tiers.txt lists: they wait for real frames, pixels or the clock
#   gates   the check_*_panel.sh panel gates; they re-run tests that fast and slow cover
#   lint    qmllint over the panel and dmenu QML, plus the Bluetooth qmlformat diff
#   all     lint, every test file whole, then the gates
#   group   the tests of the named groups of groups.txt, fast ones unless the last word
#           says slow or all; the name lint adds the lint units
#   groups  every group with its file count
#   profile runs the named groups and test files (every file when none is named) whole, times
#           each test, and prints the tests of 200 ms or more that tiers.txt does not list
#
# Every test file runs in its own process, one at a time, under the isolation wrapper
# (no Wayland, Hyprland or HARMONY_* variables) with /usr/bin ahead of the mise shims.
# A file that tiers.txt lists by test runs only the tests of the tier asked for.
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
GROUPS_FILE=$TESTS_DIR/groups.txt
KNOWN_RED_FILE=$TESTS_DIR/known-red.txt
QT_BIN=/usr/lib/qt6/bin
QT_IMPORTS=/usr/lib/qt6/qml
UNIT_TIMEOUT=${RUN_TESTS_TIMEOUT:-300}
# A test of SLOW_MS or more belongs in tiers.txt, and a listed one under FAST_AGAIN_MS could
# leave it (the thresholds the tiers.txt header gives).
SLOW_MS=200
FAST_AGAIN_MS=100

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
       bash tests/run_tests.sh group <name>... [fast|slow|all]
       bash tests/run_tests.sh groups
       bash tests/run_tests.sh profile [<group>|<test file>]...

  fast    lint, then every test that tiers.txt does not list (default)
  slow    the tests tiers.txt lists: they wait for real frames, pixels or the clock
  gates   the check_*_panel.sh panel gates (they re-run tests that fast and slow cover)
  lint    qmllint over the panel and dmenu QML, plus the Bluetooth qmlformat diff
  all     lint, every test file whole, then the gates
  group   the tests of the named groups of tests/groups.txt, fast ones unless the last
          word says slow or all; the name lint adds the lint units
  groups  every group with its file count
  profile runs the named groups and test files (every file when none is named) whole,
          times each test, and prints the tests of 200 ms or more that tiers.txt does not list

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

# --- Groups and tiers --------------------------------------------------------------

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

# Reads groups.txt into GROUP_NAMES (its [sections], in file order) and the parallel arrays
# GLOB_SECTION and GLOB_PATTERN (one element per path line).
load_groups() {
    local line section=
    GROUP_NAMES=()
    GLOB_SECTION=()
    GLOB_PATTERN=()
    while IFS= read -r line; do
        line=${line%%#*}
        line=${line//[[:space:]]/}
        [[ -z $line ]] && continue
        if [[ $line == \[*\] ]]; then
            section=${line:1:${#line}-2}
            GROUP_NAMES+=("$section")
        elif [[ -z $section ]]; then
            echo "run_tests.sh: groups.txt lists $line before any [group]" >&2
            return 1
        else
            GLOB_SECTION+=("$section")
            GLOB_PATTERN+=("$line")
        fi
    done <"$GROUPS_FILE"
}

# Sets GROUP to the group of a test file: the first section with a pattern that matches it,
# or "ungrouped".
group_of() {
    local i
    GROUP=ungrouped
    for i in "${!GLOB_PATTERN[@]}"; do
        # shellcheck disable=SC2053  # the unquoted pattern is the glob
        if [[ $1 == ${GLOB_PATTERN[i]} ]]; then
            GROUP=${GLOB_SECTION[i]}
            return
        fi
    done
}

# Fails when a groups.txt pattern matches no test file or two groups claim one file, and
# warns about test files that are in no group.
check_groups() {
    local rel i hits status=0
    local -A used=()
    local -a ungrouped=()
    while IFS= read -r rel; do
        hits=
        for i in "${!GLOB_PATTERN[@]}"; do
            # shellcheck disable=SC2053  # the unquoted pattern is the glob
            if [[ $rel == ${GLOB_PATTERN[i]} ]]; then
                used[$i]=1
                [[ " $hits " == *" ${GLOB_SECTION[i]} "* ]] || hits+=" ${GLOB_SECTION[i]}"
            fi
        done
        case $hits in
            '') ungrouped+=("$rel") ;;
            *' '*' '*)
                echo "run_tests.sh: groups.txt puts $rel in more than one group:$hits" >&2
                status=1
                ;;
        esac
    done <"$STATE_DIR/all-files"
    for i in "${!GLOB_PATTERN[@]}"; do
        if [[ -z ${used[$i]:-} ]]; then
            echo "run_tests.sh: groups.txt pattern matches no test file: [${GLOB_SECTION[i]}] ${GLOB_PATTERN[i]}" >&2
            status=1
        fi
    done
    if ((${#ungrouped[@]})); then
        echo "run_tests.sh: in no group, add to groups.txt: ${ungrouped[*]}" >&2
    fi
    return "$status"
}

# Reads tiers.txt into SLOW_LISTED (the files it lists) and SLOW_TESTS (for each file, the
# tests it names, space separated; empty when the whole file is listed).
load_tiers() {
    local line path='' name
    declare -gA SLOW_LISTED=() SLOW_TESTS=()
    while IFS= read -r line; do
        line=${line%%#*}
        name=${line//[[:space:]]/}
        [[ -z $name ]] && continue
        if [[ $line == [[:space:]]* ]]; then
            if [[ -z $path ]]; then
                echo "run_tests.sh: tiers.txt names the test $name before any file" >&2
                return 1
            fi
            SLOW_TESTS[$path]+="$name "
        else
            path=$name
            if [[ -n ${SLOW_LISTED[$path]:-} ]]; then
                echo "run_tests.sh: tiers.txt lists $path twice" >&2
                return 1
            fi
            SLOW_LISTED[$path]=1
        fi
    done <"$TIERS_FILE"
}

# Fails when tiers.txt lists a path that is not a test file.
check_tiers() {
    local path status=0
    for path in "${!SLOW_LISTED[@]}"; do
        if ! grep -q -x -F "$path" "$STATE_DIR/all-files"; then
            ((status)) || echo "run_tests.sh: tiers.txt lists files that are not tests:" >&2
            echo "$path" >&2
            status=1
        fi
    done
    return "$status"
}

# Sets SELECTED to what tier $2 (fast, slow or all) runs of the test file $1: "-" for
# nothing, "" for the whole file, otherwise the names of the tests, space separated.
select_tests() {
    local rel=$1 tier=$2 defined unknown
    SELECTED=
    [[ $tier == all ]] && return 0
    if [[ -z ${SLOW_LISTED[$rel]:-} ]]; then
        [[ $tier == slow ]] && SELECTED=-
        return 0
    fi
    if [[ -z ${SLOW_TESTS[$rel]:-} ]]; then
        [[ $tier == fast ]] && SELECTED=-
        return 0
    fi
    defined=$(static_names "$rel")
    # shellcheck disable=SC2086  # test names hold no spaces or glob characters
    unknown=$(printf '%s\n' ${SLOW_TESTS[$rel]} | grep -x -F -v -f <(printf '%s\n' "$defined") || true)
    if [[ -n $unknown ]]; then
        echo "run_tests.sh: tiers.txt names tests that $rel does not define:" >&2
        echo "$unknown" >&2
        return 1
    fi
    if [[ $tier == slow ]]; then
        SELECTED=${SLOW_TESTS[$rel]% }
    else
        # shellcheck disable=SC2086
        SELECTED=$(printf '%s\n' "$defined" | grep -x -F -v -f <(printf '%s\n' ${SLOW_TESTS[$rel]}) | paste -s -d ' ' -)
        [[ -z $SELECTED ]] && SELECTED=-
    fi
    return 0
}

# Adds the units of a tier (fast, slow or all) to PLAN: every test file, or the files of
# the groups in WANT_GROUP when it has any.
plan_tests() {
    local tier=$1 rel
    while IFS= read -r rel; do
        if ((${#WANT_GROUP[@]})); then
            group_of "$rel"
            [[ -n ${WANT_GROUP[$GROUP]:-} ]] || continue
        fi
        select_tests "$rel" "$tier" || return 1
        [[ $SELECTED == - ]] && continue
        PLAN+=("$(suite_of "$rel")|$rel|$SELECTED")
        # Some dmenu tests skip on the software backend, so they run on RHI as well.
        [[ $rel == dmenu/tests/tst_*.qml ]] && PLAN+=("qml-dmenu-rhi|$rel|$SELECTED")
    done <"$STATE_DIR/all-files"
    return 0
}

# Plans the arguments of `group`: group names, then optionally fast, slow or all. The name
# lint stands for the lint units.
plan_group() {
    local tier=fast name group known want_lint=0
    local -a names=("$@")
    if ((${#names[@]})); then
        case ${names[-1]} in
            fast | slow | all)
                tier=${names[-1]}
                unset 'names[-1]'
                ;;
        esac
    fi
    if ((${#names[@]} == 0)); then
        echo "run_tests.sh: group needs a name; run: run_tests.sh groups" >&2
        return 1
    fi
    for name in "${names[@]}"; do
        if [[ $name == lint ]]; then
            want_lint=1
            continue
        fi
        known=0
        for group in "${GROUP_NAMES[@]}"; do
            [[ $group == "$name" ]] && known=1
        done
        if ((!known)); then
            echo "run_tests.sh: no group named $name; the groups are: ${GROUP_NAMES[*]}" >&2
            return 1
        fi
        WANT_GROUP[$name]=1
    done
    ((want_lint)) && plan_lint
    if ((${#WANT_GROUP[@]})); then
        plan_tests "$tier" || return 1
    fi
    return 0
}

# Prints each group with the number of its test files, and how many of them tiers.txt lists.
list_groups() {
    local rel name listed total
    local -A files=() slow=()
    while IFS= read -r rel; do
        group_of "$rel"
        files[$GROUP]=$((${files[$GROUP]:-0} + 1))
        [[ -n ${SLOW_LISTED[$rel]:-} ]] && slow[$GROUP]=$((${slow[$GROUP]:-0} + 1))
    done <"$STATE_DIR/all-files"
    printf '%-12s %5s %s\n' group files "listed in tiers.txt"
    for name in "${GROUP_NAMES[@]}" ungrouped; do
        total=${files[$name]:-0}
        listed=${slow[$name]:-0}
        [[ $name == ungrouped && $total == 0 ]] && continue
        printf '%-12s %5d %d\n' "$name" "$total" "$listed"
    done
}

# Plans the arguments of `profile`: group names and test files (a path, or a file name), each
# run whole; with none, every test file.
plan_profile() {
    local arg rel group found
    PROFILE_DIR=$STATE_DIR/profile
    PROFILE_FILE=$STATE_DIR/profile.tsv
    mkdir -p "$PROFILE_DIR" || return 1
    : >"$PROFILE_FILE"
    if (($# == 0)); then
        plan_tests all
        return
    fi
    local -a picked=()
    for arg in "$@"; do
        found=0
        for group in "${GROUP_NAMES[@]}"; do
            if [[ $group == "$arg" ]]; then
                WANT_GROUP[$arg]=1
                found=1
            fi
        done
        ((found)) && continue
        while IFS= read -r rel; do
            if [[ $rel == "$arg" || $rel == */"$arg" ]]; then
                picked+=("$rel")
                found=1
            fi
        done <"$STATE_DIR/all-files"
        if ((!found)); then
            echo "run_tests.sh: $arg is neither a group nor a test file; run: run_tests.sh groups" >&2
            return 1
        fi
    done
    if ((${#WANT_GROUP[@]})); then
        plan_tests all || return 1
    fi
    for rel in "${picked[@]}"; do
        group_of "$rel"
        [[ -n ${WANT_GROUP[$GROUP]:-} ]] && continue
        PLAN+=("$(suite_of "$rel")|$rel|")
    done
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
    for path in "$TIERS_FILE" "$GROUPS_FILE" "$KNOWN_RED_FILE"; do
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
# and UNIT_CMD for a plan entry. $3 names the tests to run when it is not the whole file:
# Suite::test for QML, module.Class.test for Python.
unit_command() {
    local suite=$1 rel=$2 funcs=${3:-} base=${2##*/} name
    local -a files
    UNIT_ID=$rel
    case $suite in
        qml-panel | qml-components | qml-dmenu | qml-dmenu-rhi)
            UNIT_CWD=$ROOT_DIR/${rel%%/*}
            if [[ $suite == qml-dmenu ]]; then
                UNIT_CMD=("${QML_SOFTWARE_ENV[@]}")
            else
                UNIT_CMD=("${QML_ENV[@]}")
            fi
            if [[ $rel == harmony-panel/tests/tst_TrayItemIcon.qml || $rel == harmony-panel/tests/tst_NotificationList.qml || $rel == harmony-panel/tests/tst_CommandRunner.qml ]]; then
                # These fixtures read production QML without loading native services.
                UNIT_CMD+=(QML_XHR_ALLOW_FILE_READ=1)
            fi
            UNIT_CMD+=("$QT_BIN/qmltestrunner" -input "tests/$base")
            # shellcheck disable=SC2206  # test names hold no spaces or glob characters
            UNIT_CMD+=($funcs)
            # qmltestrunner writes each test's duration in xml, beside the usual output.
            [[ -n $PROFILE_DIR ]] && UNIT_CMD+=(-o "$PROFILE_DIR/${suite}_${base}.xml,xml" -o "-,txt")
            ;;
        py-panel | py-dmenu)
            UNIT_CWD=$ROOT_DIR/${rel%%/*}
            UNIT_CMD=(PYTHONDONTWRITEBYTECODE=1 dbus-run-session -- python3 -m unittest discover
                -s tests -p "$base" -v)
            # A pattern with a * is matched against the whole module.Class.test name.
            for name in $funcs; do
                UNIT_CMD+=(-k "*.${name#*.}")
            done
            [[ -n $PROFILE_DIR ]] && UNIT_CMD+=(--durations 0)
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
            UNIT_CMD=(python3 -B "$TESTS_DIR/qmllint.py" -W 0 -I "$QT_IMPORTS" -i components/qmldir "${files[@]}" ../panel.qml ../notifications.qml BatteryPresentation.js)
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
    local suite=$1 rel=$2 log=$3 rc=$4 funcs=${5:-}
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
    # Python file that ran to its summary counts as every test it ran; that only
    # matters for a file that has known-red tests. A gate runs only some rows of a test,
    # so it cannot show that a test function is green.
    case $suite in
        qml-*) qml_passed_names "$log" >>"$PASSED_FILE" ;;
        py-*)
            if grep -q "^$(basename "$rel" .py)\\." "$KNOWN_FILE" && grep -q '^Ran [0-9]* test' "$log"; then
                if [[ -n $funcs ]]; then
                    # shellcheck disable=SC2086  # test names hold no spaces or glob characters
                    printf '%s\n' $funcs >>"$PASSED_FILE"
                else
                    static_names "$rel" >>"$PASSED_FILE"
                fi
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
    local entry=$1 index=$2 total=$3 suite rel funcs log detail=
    IFS='|' read -r suite rel funcs <<<"$entry"
    unit_command "$suite" "$rel" "$funcs"
    log=$LOG_DIR/${suite}_${rel##*/}
    log=${log//:/_}.log
    execute "$log"
    evaluate "$suite" "$rel" "$log" "$RC" "$funcs"
    [[ -n $PROFILE_DIR ]] && collect_durations "$suite" "$rel" "$log"

    if [[ -z ${SUITE_MS[$suite]:-} ]]; then
        SUITE_ORDER+=("$suite")
    fi
    SUITE_MS[$suite]=$((${SUITE_MS[$suite]:-0} + ELAPSED_MS))
    TOTAL_FILE_MS=$((TOTAL_FILE_MS + ELAPSED_MS))
    case $suite in
        lint-* | gate) ;;
        *)
            group_of "$rel"
            if [[ -z ${GROUP_MS[$GROUP]:-} ]]; then
                GROUP_ORDER+=("$GROUP")
            fi
            GROUP_MS[$GROUP]=$((${GROUP_MS[$GROUP]:-0} + ELAPSED_MS))
            ;;
    esac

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
    # A file that runs only some of its tests says how many.
    [[ -n $funcs ]] && rel+=" ($(wc -w <<<"$funcs") tests)"
    printf '[%*d/%d] %-7s %6ss  %-14s %s%s\n' "${#total}" "$index" "$total" "$UNIT_STATE" \
        "$(format_seconds "$ELAPSED_MS")" "$suite" "$rel" "$detail"
}

# Appends "path<TAB>test<TAB>milliseconds" to the profile for each test of a finished unit
# that did not skip, from the xml qmltestrunner wrote or from unittest's list of durations.
collect_durations() {
    local suite=$1 rel=$2 log=$3 xml
    xml=$PROFILE_DIR/${suite}_${rel##*/}.xml
    case $suite in
        qml-*)
            [[ -r $xml ]] || return 0
            awk -v rel="$rel" '
                /^  <TestFunction name="/ {
                    name = $0
                    sub(/^  <TestFunction name="/, "", name)
                    sub(/".*$/, "", name)
                    skipped = 0
                    next
                }
                /^    <Incident type="skip"/ { skipped = 1 }
                /^    <Duration msecs="/ && name != "" {
                    ms = $0
                    sub(/^    <Duration msecs="/, "", ms)
                    sub(/".*$/, "", ms)
                    if (!skipped && name ~ /::test_/) printf "%s\t%s\t%s\n", rel, name, ms
                    next
                }
                /^  <\/TestFunction>/ { name = "" }
            ' "$xml" >>"$PROFILE_FILE"
            ;;
        py-*)
            awk -v rel="$rel" '
                FILENAME == ARGV[1] { skipped[$0] = 1; next }
                /^[0-9]+\.[0-9]+s +[A-Za-z0-9_]+ \([A-Za-z0-9_.]+\)/ {
                    ms = $1
                    sub(/s$/, "", ms)
                    id = $0
                    sub(/^[^(]*\(/, "", id)
                    sub(/\).*$/, "", id)
                    if (!(id in skipped)) printf "%s\t%s\t%.0f\n", rel, id, ms * 1000
                }
            ' <(py_skipped_names "$log") "$log" >>"$PROFILE_FILE"
            ;;
    esac
}

# Prints, as tiers.txt lines, the tests of SLOW_MS or more that tiers.txt does not list, and
# the listed ones that took under FAST_AGAIN_MS. A file whose other tests add up to under
# FAST_AGAIN_MS is suggested whole.
profile_report() {
    local rel name ms key path whole
    local -A time_of=() add=() rest=() listed_ms=() count=()
    local -a again_files=()
    while IFS=$'\t' read -r rel name ms; do
        ms=${ms%.*}
        key=$rel$'\t'$name
        # The dmenu QML files run on two backends: keep the slower run of each test.
        if [[ -z ${time_of[$key]:-} || $ms -gt ${time_of[$key]} ]]; then
            time_of[$key]=$ms
        fi
    done <"$PROFILE_FILE"
    for key in "${!time_of[@]}"; do
        rel=${key%%$'\t'*}
        name=${key#*$'\t'}
        ms=${time_of[$key]}
        count[$rel]=$((${count[$rel]:-0} + 1))
        if [[ -n ${SLOW_LISTED[$rel]:-} && -z ${SLOW_TESTS[$rel]:-} ]]; then
            # The whole file is listed: only its slowest test says whether it could leave.
            ((ms > ${listed_ms[$rel]:--1})) && listed_ms[$rel]=$ms
        elif [[ " ${SLOW_TESTS[$rel]:-} " == *" $name "* ]]; then
            ((ms < FAST_AGAIN_MS)) && again_files+=("$rel"$'\t'"$name"$'\t'"$ms")
        elif ((ms >= SLOW_MS)); then
            add[$rel]+="$name"$'\t'"$ms"$'\n'
        else
            rest[$rel]=$((${rest[$rel]:-0} + ms))
        fi
    done
    echo
    if ((${#add[@]} == 0)); then
        echo "profile: every test of $SLOW_MS ms or more is listed in tiers.txt"
    else
        echo "tiers.txt: not listed, $SLOW_MS ms or more. Add these lines (a path alone lists the whole file):"
        while IFS= read -r path; do
            whole=0
            if [[ -n ${SLOW_LISTED[$path]:-} ]]; then
                printf '%s    # already listed: add the names under its line\n' "$path"
            elif ((${rest[$path]:-0} < FAST_AGAIN_MS)); then
                printf '%s    # whole file: its other tests take %d ms\n' "$path" "${rest[$path]:-0}"
                whole=1
            else
                printf '%s\n' "$path"
            fi
            while IFS=$'\t' read -r name ms; do
                [[ -z $name ]] && continue
                # A file listed whole needs no names; they stay as comments to show why.
                if ((whole)); then
                    printf '    # %s    %d ms\n' "$name" "$ms"
                else
                    printf '    %s    # %d ms\n' "$name" "$ms"
                fi
            done < <(printf '%s' "${add[$path]}" | sort)
        done < <(printf '%s\n' "${!add[@]}" | sort)
    fi
    for rel in "${!listed_ms[@]}"; do
        ((${listed_ms[$rel]} < FAST_AGAIN_MS)) && again_files+=("$rel"$'\t'"(whole file)"$'\t'"${listed_ms[$rel]}")
    done
    if ((${#again_files[@]})); then
        echo
        echo "tiers.txt: listed, but the slowest test took under $FAST_AGAIN_MS ms. These could be fast:"
        printf '%s\n' "${again_files[@]}" | sort | while IFS=$'\t' read -r rel name ms; do
            printf '%s: %s (%d ms)\n' "$rel" "$name" "$ms"
        done
    fi
}

# --- Report ----------------------------------------------------------------------

# Prints the totals and the NEW RED and NOW GREEN lines; returns 1 when there is any NEW RED.
report() {
    local failed=$STATE_DIR/failed.sorted passed=$STATE_DIR/passed.sorted
    local skipped=$STATE_DIR/skipped.sorted known=$KNOWN_FILE
    local new green name suite group failing_count new_count green_count times='' group_times=''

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
    for group in "${GROUP_ORDER[@]}"; do
        group_times+="$group $(format_seconds "${GROUP_MS[$group]}")s, "
    done
    echo
    echo "time: ${times%, }"
    [[ -n $group_times ]] && echo "groups: ${group_times%, }"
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
    declare -gA SUITE_MS=() GROUP_MS=() WANT_GROUP=() SLOW_LISTED=() SLOW_TESTS=()
    SUITE_ORDER=()
    GROUP_ORDER=()
    GROUP_NAMES=()
    GLOB_SECTION=()
    GLOB_PATTERN=()
    TOTAL_FILE_MS=0
    CHILD=
    PLAN=()
    PROFILE_DIR=
    PROFILE_FILE=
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
    local command=${1:-fast} status
    case $command in
        fast | slow | gates | all | lint | group | groups | profile) ;;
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
        fast | slow | all | group | groups | profile)
            all_test_files >"$STATE_DIR/all-files"
            load_groups && load_tiers && check_tiers && check_groups || return 2
            ;;
    esac
    case $command in
        fast) plan_lint && plan_tests fast ;;
        slow) plan_tests slow ;;
        gates) plan_gates ;;
        lint) plan_lint ;;
        all) plan_lint && plan_tests all && plan_gates ;;
        group) shift && plan_group "$@" ;;
        profile) shift && plan_profile "$@" ;;
        groups)
            list_groups
            return 0
            ;;
    esac || return 2

    printf 'run_tests.sh %s: %d units, %s (%s), %d known-red names\n' "$command" "${#PLAN[@]}" \
        "$(command -v python3)" "$(python3 -V 2>&1)" "$(wc -l <"$KNOWN_FILE")"
    run_plan
    report
    status=$?
    [[ $command == profile ]] && profile_report
    return "$status"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
