.pragma library

// Native ownership is one-way until another explicit keyboard request.
function begin(keyboard) {
    return {bootstrap: keyboard, point: null, pending: false};
}

function sample(state, point, pressed) {
    if (!state.bootstrap)
        return state;
    const changed = state.point !== null && (state.point.x !== point.x || state.point.y !== point.y);
    return {
        bootstrap: !(changed && !pressed),
        point: {x: point.x, y: point.y},
        pending: state.pending || changed && pressed
    };
}

function release(state) {
    return state.pending ? begin(false) : state;
}
