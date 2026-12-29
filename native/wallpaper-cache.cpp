#include <QColorSpace>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QImageWriter>
#include <QPainter>
#include <QSaveFile>

#include <cerrno>
#include <cstdio>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace {
constexpr qint64 maxPixels = 64 * 1024 * 1024;
constexpr auto cacheName = "source.jpg";
const QColor tint(16, 14, 13);

bool fail(const char *reason)
{
    std::fprintf(stderr, "harmony wallpaper cache: %s\n", reason);
    return false;
}

bool raster(const QByteArray &format)
{
    return !format.isEmpty() && format != "svg" && format != "svgz" && format != "pdf";
}

bool bounded(const QSize &size)
{
    return !size.isEmpty() && qint64(size.width()) * size.height() <= maxPixels;
}

QImage decode(const QString &path)
{
    // Open nonblocking so a FIFO cannot stall before the regular-file check.
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) {
        fail("cannot open source image");
        return {};
    }
    struct stat info {};
    QFile file;
    if (::fstat(fd, &info) != 0 || !S_ISREG(info.st_mode)
        || !file.open(fd, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle)) {
        ::close(fd);
        fail("cannot read source as a regular file");
        return {};
    }

    QImageReader reader(&file);
    reader.setDecideFormatFromContent(true);
    if (!reader.canRead() || !raster(reader.format())) {
        fail("unsupported raster format (check installed Qt image plugins)");
        return {};
    }
    const QSize original = reader.size();
    if (!bounded(original)) {
        fail("source dimensions unavailable or exceed the pixel budget");
        return {};
    }
    reader.setAutoTransform(true);
    QImage image = reader.read();
    if (!bounded(image.size())) {
        fail("image decode failed or exceeded the pixel budget");
        return {};
    }
    if (image.colorSpace().isValid())
        image.convertToColorSpace(QColorSpace::SRgb);
    QImage opaque(image.size(), QImage::Format_RGB32);
    if (opaque.isNull()) {
        fail("could not allocate session cache image");
        return {};
    }
    opaque.fill(tint);
    QPainter painter(&opaque);
    painter.drawImage(QPoint(0, 0), image);
    painter.end();
    return opaque;
}

bool clear(const QString &path)
{
    if (::unlink(QFile::encodeName(path).constData()) != 0 && errno != ENOENT)
        return fail("cannot clear cache image");
    return true;
}

bool writeSessionCache(const QString &path, const QImage &image)
{
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner))
        return fail("cannot create cache file with the required permissions");
    QImageWriter writer(&file, "jpeg");
    writer.setQuality(95);
    if (!writer.write(image) || !file.commit())
        return fail("cannot publish cache image");
    return true;
}

} // namespace

int main(int argc, char **argv)
{
    const QByteArray command = argc > 1 ? argv[1] : "";
    if (argc != (command == "--prepare" ? 3 : 2)
        || (command != "--formats" && command != "--prepare" && command != "--clear")) {
        fail("expected --formats, --prepare FILE, or --clear");
        return 1;
    }
    const QString source = command == "--prepare" ? QFile::decodeName(argv[2]) : QString();
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    QImageReader::setAllocationLimit(256);
    if (command == "--formats") {
        for (const QByteArray &format : QImageReader::supportedImageFormats())
            if (raster(format))
                std::printf("%s\n", format.constData());
        return 0;
    }

    auto home = qEnvironmentVariable("XDG_CACHE_HOME");
    if (home.isEmpty())
        home = QDir::homePath() + "/.cache";
    const QString cache = home + "/harmony/lock";
    const QString path = cache + "/" + cacheName;
    ::umask(0077);
    if (command == "--prepare") {
        const QImage image = decode(source);
        if (image.isNull())
            return 1;
        if (!QDir().mkpath(cache)) {
            fail("cannot create private cache directory");
            return 1;
        }
        if (!writeSessionCache(path, image))
            return 1;
    } else if (!clear(path)) {
        return 1;
    }
    return 0;
}
