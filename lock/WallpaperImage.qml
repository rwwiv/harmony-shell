import QtQuick

Image {
    // Match the preloader's decode without resizing the source to the blur buffer.
    asynchronous: true
    cache: true
    fillMode: Image.PreserveAspectCrop
    visible: false
}
