pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

Controls.ScrollView {
    id: root

    required property var style
    property var startupVariants: []
    property string _account: "alex"
    property string _session: "hyprland"
    property string _layout: "us"
    property int _requestRevision: 0
    property string _powerFeedback: "No system action is performed."
    readonly property real sampleWidth: Math.min(280, availableWidth)
    property bool _ready: false

    function closeMenus() {
        accountChoice.closeMenu();
        sessionChoice.closeMenu();
        layoutChoice.closeMenu();
        powerChoice.closeMenu();
        pendingPower.closeMenu();
        failedPower.closeMenu();
        displaySpecimen.closeMenus();
    }
    function reset() {
        _requestRevision++;
        closeMenus();
        displaySpecimen.reset();
    }
    onVisibleChanged: if (_ready && !visible)
        reset()
    Component.onCompleted: _ready = true
    Connections {
        target: root.contentItem
        function onContentYChanged() {
            if (root._ready)
                root.closeMenus();
        }
    }

    clip: true
    contentWidth: availableWidth
    Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff

    component Heading: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        font.pixelSize: root.style.subjectSize
        color: root.style.foreground
        wrapMode: Text.Wrap
    }

    component Caption: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        font.pixelSize: root.style.quietSize
        color: root.style.secondary
        wrapMode: Text.Wrap
    }

    component Copy: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        font.pixelSize: root.style.contentSize
        color: root.style.foreground
        wrapMode: Text.Wrap
    }

    component Sample: ColumnLayout {
        width: root.sampleWidth
        spacing: root.style.spaceRelated
    }

    component Group: Flow {
        Layout.fillWidth: true
        spacing: root.style.spaceGroup
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: root.style.spaceGroup

        Caption {
            text: "Native logical size · local preview only. Use sample text, not a real credential."
        }

        Heading {
            text: "Startup styles"
        }

        Group {
            Repeater {
                model: root.startupVariants
                delegate: Sample {
                    id: startupSample
                    required property var modelData
                    Caption {
                        text: startupSample.modelData.label
                    }
                    StatusLabel {
                        style: root.style
                        text: "Starting session…"
                        inlineActivity: startupSample.modelData.value === "inline"
                    }
                    Item {
                        implicitWidth: root.style.fieldWidth
                        implicitHeight: root.style.fieldHeight
                        StartupIndicator {
                            style: root.style
                            variant: startupSample.modelData.value
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: root.style.activityTopInset
                            visible: startupSample.modelData.value !== "inline"
                        }
                    }
                }
            }
        }

        Caption {
            text: "All three options at native size. Motion pauses the activity loops; in-field pending feedback remains static. Use Scene and the Startup selector for the full composition."
        }

        Heading {
            text: "Credentials"
        }

        Group {
            Sample {
                Caption {
                    text: "Concealed / revealed / focus"
                }
                CredentialField {
                    id: editable

                    style: root.style
                    prompt: "Password"
                    requestKey: "gallery-editable-" + root._requestRevision
                    available: true
                    onSubmitted: {
                        // Deliberately ignore the response; retain only presentation state.
                        submissionNote.text = "Sample submitted; draft cleared.";
                        root._requestRevision++;
                    }
                }
                Caption {
                    id: submissionNote

                    text: "Type a sample and use the eye to reveal it."
                }
                AuthButton {
                    style: root.style
                    text: "Clear sample"
                    onClicked: {
                        root._requestRevision++;
                        editable.focusInput();
                        submissionNote.text = "Sample cleared.";
                    }
                }
            }

            Sample {
                Caption {
                    text: "Caps Lock"
                }
                CredentialField {
                    style: root.style
                    prompt: "Password"
                    requestKey: "gallery-caps-" + root._requestRevision
                    capsLock: true
                    available: true
                    onSubmitted: root._requestRevision++
                }
                Caption {
                    text: "The indicator does not move the submit target."
                }
            }

            Sample {
                Caption {
                    text: "Submitting"
                }
                CredentialField {
                    style: root.style
                    prompt: "Password"
                    requestKey: "gallery-pending"
                    available: true
                    pending: true
                }
                Caption {
                    text: "Checking sample response…"
                }
            }

            Sample {
                Caption {
                    text: "Unavailable / request withdrawn"
                }
                Copy {
                    text: "The login service is unavailable."
                }
                Caption {
                    text: "No credential field is shown until a new login prompt is available."
                }
            }
        }

        Heading {
            text: "Waiting and feedback"
        }

        Group {
            Sample {
                Caption {
                    text: "Control pending"
                }
                RowLayout {
                    spacing: root.style.spaceRelated
                    StartupIndicator {
                        style: root.style
                        variant: "pending"
                    }
                    Copy {
                        text: "Verifying…"
                    }
                }
                Caption {
                    text: "The in-field dots pulse like the startup indicator and stay static with motion disabled."
                }
            }

            Sample {
                Caption {
                    text: "Short failure"
                }
                CredentialField {
                    style: root.style
                    prompt: "Password"
                    requestKey: "gallery-short-error-" + root._requestRevision
                    available: true
                    onSubmitted: root._requestRevision++
                }
                Caption {
                    Layout.minimumHeight: root.style.quietSize * 4
                    color: root.style.error
                    text: "Incorrect password. Try again."
                }
            }

            Sample {
                Caption {
                    text: "Long failure / reserved feedback"
                }
                CredentialField {
                    style: root.style
                    prompt: "Password"
                    requestKey: "gallery-long-error-" + root._requestRevision
                    available: true
                    onSubmitted: root._requestRevision++
                }
                Caption {
                    Layout.minimumHeight: root.style.quietSize * 4
                    color: root.style.error
                    text: "The login request expired before your response was accepted. Wait for a new prompt, then try signing in again."
                }
            }
        }

        Heading {
            text: "Account, session and layout"
        }

        Group {
            Sample {
                Caption {
                    text: "Greeter controls · interactive"
                }
                AuthChoice {
                    id: accountChoice
                    style: root.style
                    accessibleLabel: "Account"
                    selectedValue: root._account
                    options: [
                        {
                            label: "Alex",
                            value: "alex"
                        },
                        {
                            label: "Guest",
                            value: "guest"
                        }
                    ]
                    onChosen: value => {
                        root._requestRevision++;
                        root._account = value;
                    }
                }
                AuthChoice {
                    id: sessionChoice
                    style: root.style
                    accessibleLabel: "Session"
                    selectedValue: root._session
                    options: [
                        {
                            label: "Hyprland",
                            value: "hyprland"
                        },
                        {
                            label: "Other session",
                            value: "other"
                        }
                    ]
                    onChosen: value => root._session = value
                }
                AuthChoice {
                    id: layoutChoice
                    style: root.style
                    accessibleLabel: "Keyboard layout"
                    selectedValue: root._layout
                    options: [
                        {
                            label: "US",
                            value: "us"
                        },
                        {
                            label: "US Colemak",
                            value: "us-colemak",
                            detail: "Colemak"
                        },
                        {
                            label: "German",
                            value: "de"
                        }
                    ]
                    onChosen: value => root._layout = value
                }
                Caption {
                    text: "Selections only change this gallery. No account, session or system layout changes."
                }
            }

            Sample {
                Caption {
                    text: "Open layout menu · selected-row specimen"
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: layoutRows.implicitHeight + root.style.spaceRelated * 2
                    radius: root.style.corner
                    color: root.style.surface
                    border.color: root.style.edge
                    ColumnLayout {
                        id: layoutRows

                        anchors.fill: parent
                        anchors.margins: root.style.spaceRelated
                        spacing: root.style.spaceAttached
                        Repeater {
                            model: [
                                {
                                    label: "US",
                                    value: "us"
                                },
                                {
                                    label: "US Colemak",
                                    value: "us-colemak"
                                },
                                {
                                    label: "German",
                                    value: "de"
                                }
                            ]
                            delegate: ChoiceRow {
                                required property var modelData

                                Layout.fillWidth: true
                                style: root.style
                                label: modelData.label
                                selected: root._layout === modelData.value
                                onClicked: root._layout = modelData.value
                            }
                        }
                    }
                }
                AuthButton {
                    style: root.style
                    text: "US"
                    iconName: "keyboard"
                    enabled: false
                }
                Caption {
                    text: "Disabled control specimen. One supported session needs no selector."
                }
            }
        }

        Heading {
            text: "Power"
        }

        Group {
            Sample {
                Caption {
                    text: "Footer trigger · interactive menu"
                }
                PowerMenu {
                    id: powerChoice
                    style: root.style
                    suspendAvailable: true
                    onRequested: action => {
                        const label = ({
                                restart: "Restart",
                                shutdown: "Shut-down",
                                suspend: "Sleep"
                            })[action];
                        root._powerFeedback = label + " intent received; no action performed.";
                        closeMenu();
                    }
                }
                Caption {
                    text: root._powerFeedback
                }
                RowLayout {
                    spacing: root.style.spaceRelated
                    PowerMenu {
                        id: pendingPower
                        style: root.style
                        pending: true
                    }
                    Caption {
                        text: "Pending specimen"
                    }
                }
                RowLayout {
                    spacing: root.style.spaceRelated
                    PowerMenu {
                        id: failedPower
                        style: root.style
                        failure: "The system could not accept this request. Try again."
                        onRequested: closeMenu()
                    }
                    Caption {
                        text: "Failure specimen"
                    }
                }
            }

            Sample {
                Caption {
                    text: "Inline confirmation · persistent specimen"
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: confirmation.implicitHeight + root.style.spaceRelated * 2
                    radius: root.style.corner
                    color: root.style.surface
                    border.color: root.style.edge
                    ColumnLayout {
                        id: confirmation

                        anchors.fill: parent
                        anchors.margins: root.style.spaceRelated
                        spacing: root.style.spaceRelated
                        Copy {
                            text: "Restart this computer?"
                        }
                        RowLayout {
                            spacing: root.style.spaceRelated
                            AuthButton {
                                style: root.style
                                text: "Cancel"
                                onClicked: confirmationNote.text = "Confirmation dismissed in this sample."
                            }
                            AuthButton {
                                style: root.style
                                text: "Restart"
                                quiet: false
                                onClicked: confirmationNote.text = "Preview only; no restart was requested."
                            }
                        }
                    }
                }
                Caption {
                    id: confirmationNote

                    text: "In the live menu, Escape leaves confirmation first, then closes the menu."
                }
            }
        }

        Heading {
            text: "Displays"
        }

        DisplayPreview {
            id: displaySpecimen
            Layout.fillWidth: true
            style: root.style
        }

        Heading {
            text: "Symbol and fallback"
        }

        Group {
            Sample {
                RowLayout {
                    spacing: root.style.spaceGroup
                    HarmonyMark {
                        style: root.style
                    }
                    HarmonyMark {
                        style: root.style
                        missing: true
                    }
                    AuthIcon {
                        kind: "user"
                        color: root.style.secondary
                    }
                }
                Caption {
                    text: "Harmony outline, missing-art fallback and account fallback. Artwork remains independent of font availability."
                }
            }

            Sample {
                Flow {
                    Layout.fillWidth: true
                    spacing: root.style.spaceGroup
                    Repeater {
                        model: ["eye", "eye-off", "submit", "caps", "power", "restart", "shutdown", "down", "check", "keyboard", "user", "back", "close", "expand"]
                        delegate: AuthIcon {
                            required property string modelData

                            kind: modelData
                            color: root.style.foreground
                        }
                    }
                }
                Caption {
                    text: "Shared neutral symbols at their native size."
                }
            }
        }
    }
}
