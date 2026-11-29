.pragma library

function projectedEnd(offset, velocity) {
    return offset + 0.4 * Math.max(-2500, Math.min(2500, velocity));
}

function shouldDismiss(offset, velocity, width) {
    return projectedEnd(offset, velocity) >= width / 2;
}

function recentVelocity(velocity, lastMotionTime, now) {
    return now - lastMotionTime <= 100 ? velocity : 0;
}
