import QtQuick

Image {
    // Identical size and cache options let the lock surfaces reuse the decode
    // held by the invisible preloader. Each lock uses a fresh source URL.
    asynchronous: true
    cache: true
    fillMode: Image.PreserveAspectCrop
    sourceSize: Qt.size(2560, 2560)
    visible: false
}
