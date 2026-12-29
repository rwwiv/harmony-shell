import QtQuick
import Quickshell

// Measure from activation to Qt frame submission, not compositor presentation.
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
            firstFrameMs: null,
            firstVisibleFrameMs: null,
            firstSettledFrameMs: null,
            firstContentFrameMs: null,
            fullyRenderedMs: null,
            renderedContent: null,
            stages: [],
            frames: [],
            framesTruncated: false
        };
        // Tuple may wait for both its first state snapshot and the initial list.
        deadline.interval = kind === "tuple" ? 12000 : 3000;
        deadline.restart();
    }

    function mark(name) {
        if (sample && sample.stages.length < 32)
            sample.stages.push([name, clock.elapsedMs()]);
    }

    function frame(contentHeight, surfaceHeight, progress, visible, settled, contentState) {
        const result = sample;
        if (!result)
            return;
        const elapsed = clock.elapsedMs();
        result.firstFrameMs = result.firstFrameMs ?? elapsed;
        if (result.frames.length < 128)
            result.frames.push([elapsed, Math.round(contentHeight), Math.round(surfaceHeight), Math.round(progress * 1000) / 1000]);
        else
            result.framesTruncated = true;
        if (!visible)
            return;
        result.firstVisibleFrameMs = result.firstVisibleFrameMs ?? elapsed;
        if (settled)
            result.firstSettledFrameMs = result.firstSettledFrameMs ?? elapsed;
        if (contentState === "loading")
            return;
        result.firstContentFrameMs = result.firstContentFrameMs ?? elapsed;
        if (settled) {
            result.fullyRenderedMs = elapsed;
            result.renderedContent = contentState;
            finish("complete");
        }
    }

    function finish(outcome) {
        if (!sample)
            return;
        deadline.stop();
        const result = sample;
        result.outcome = outcome;
        result.totalMs = clock.elapsedMs();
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
