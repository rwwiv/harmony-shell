import QtQuick
import Quickshell

// Temporary diagnostic: no polling or serialization on the frame path.
Scope {
    id: root

    property var sample: null

    function begin(kind, reusedContent, retainedSurface) {
        finish("superseded");
        clock.restart();
        sample = {
            kind: kind,
            startedAt: new Date().toISOString(),
            reusedContent: reusedContent,
            retainedSurface: retainedSurface,
            stages: [],
            frames: [],
            framesTruncated: false
        };
        deadline.restart();
    }

    function mark(name) {
        if (sample && sample.stages.length < 32)
            sample.stages.push([name, clock.elapsedMs()]);
    }

    function frame(contentHeight, surfaceHeight, progress) {
        if (!sample)
            return;
        if (sample.frames.length < 128)
            sample.frames.push([clock.elapsedMs(), Math.round(contentHeight), Math.round(surfaceHeight), Math.round(progress * 1000) / 1000]);
        else
            sample.framesTruncated = true;
    }

    function finish(outcome) {
        if (!sample)
            return;
        deadline.stop();
        const result = sample;
        result.outcome = outcome;
        result.totalMs = clock.elapsedMs();
        result.firstFrameMs = result.frames.length ? result.frames[0][0] : null;
        result.maxFrameGapMs = null;
        for (let i = 1; i < result.frames.length; ++i)
            result.maxFrameGapMs = Math.max(result.maxFrameGapMs || 0, result.frames[i][0] - result.frames[i - 1][0]);
        sample = null;
        console.info("harmony opening timing: " + JSON.stringify(result));
    }

    ElapsedTimer {
        id: clock
    }

    Timer {
        id: deadline
        interval: 3000
        onTriggered: root.finish("timeout")
    }
}
