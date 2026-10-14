.pragma library
.import "CaptureRequest.js" as Request

function allowed(mode, recordingActive, recordingBusy, captureBusy, launchPending) {
    return (recordingActive === false || recordingActive === null || recordingActive === true)
        && Request.allowed(mode, recordingActive)
        && !recordingBusy && !captureBusy && !launchPending;
}
