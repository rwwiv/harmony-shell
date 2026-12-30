#include <QBuffer>
#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QIcon>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QProcess>
#include <QSet>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <cstdio>
#include <filesystem>
#include <stdexcept>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "launcher-search.hpp"

namespace {
namespace fs = std::filesystem;
constexpr qsizetype maxIconRequest = 1024 * 1024;
constexpr qsizetype maxIconResponse = 32 * 1024 * 1024;
constexpr qsizetype maxImageBytes = 8 * 1024 * 1024;
constexpr qint64 maxImagePixels = 16 * 1024 * 1024;

QStringList iconRoots()
{
    const QString home = QDir::homePath();
    auto data = qEnvironmentVariable("XDG_DATA_HOME");
    if (data.isEmpty())
        data = home + "/.local/share";
    auto dataDirs = qEnvironmentVariable("XDG_DATA_DIRS");
    if (dataDirs.isEmpty())
        dataDirs = "/usr/local/share:/usr/share";
    const auto dirs = dataDirs.split(':', Qt::SkipEmptyParts);
    QStringList roots{data + "/icons", home + "/.icons"};
    for (const auto &dir : dirs)
        roots << dir + "/icons";
    roots << data + "/pixmaps";
    for (const auto &dir : dirs)
        roots << dir + "/pixmaps";
    return roots;
}

// A missing export root is normal. Do not publish an empty index over a
// previously readable root if enumeration failed for another reason.
QList<QFileInfo> entries(const QString &root)
{
    std::error_code error;
    fs::directory_iterator it(QFile::encodeName(root).constData(), error);
    if (error == std::errc::no_such_file_or_directory)
        return {};
    if (error)
        throw fs::filesystem_error("scan directory", QFile::encodeName(root).constData(), error);
    QList<QFileInfo> result;
    for (const auto &entry : it)
        result.emplaceBack(QFile::decodeName(entry.path().c_str()));
    std::sort(result.begin(), result.end(), [](const QFileInfo &a, const QFileInfo &b) {
        return a.fileName() < b.fileName();
    });
    return result;
}

const QStringList iconExtensions{"svg", "png", "xpm"};

QJsonObject looseIcons(const QStringList &roots, bool strict = true)
{
    QJsonObject icons;
    for (const auto &root : roots) {
        QList<QFileInfo> children;
        try {
            children = entries(root);
        } catch (const fs::filesystem_error &error) {
            if (strict)
                throw;
            std::fprintf(stderr, "harmony launcher media: cannot preload loose icons: %s\n", error.what());
            continue;
        }
        for (const auto &extension : iconExtensions) {
            for (const auto &entry : children) {
                if (entry.suffix() != extension || !entry.isFile())
                    continue;
                const auto source = QUrl::fromLocalFile(entry.absoluteFilePath()).toString(QUrl::FullyEncoded);
                if (!icons.contains(entry.completeBaseName()))
                    icons.insert(entry.completeBaseName(), source);
                if (!icons.contains(entry.fileName()))
                    icons.insert(entry.fileName(), source);
            }
        }
    }
    return icons;
}

QByteArray readRequest(qsizetype limit)
{
    QFile input;
    if (!input.open(stdin, QIODevice::ReadOnly))
        throw std::runtime_error("cannot open request pipe");
    const auto line = input.readLine(limit + 2);
    if (line.isEmpty() || line.size() > limit)
        throw std::runtime_error("missing or oversized request");
    return line;
}

void publish(const QByteArray &frame)
{
    if (std::fwrite(frame.constData(), 1, size_t(frame.size()), stdout) != size_t(frame.size())
        || std::fputc('\n', stdout) == EOF || std::fflush(stdout) != 0)
        throw std::runtime_error("cannot write response");
}

template<typename Image>
QString pngData(const Image &image)
{
    QBuffer buffer;
    if (!buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG"))
        throw std::runtime_error("cannot encode PNG");
    return "data:image/png;base64," + QString::fromLatin1(buffer.data().toBase64());
}

int refreshIcons()
{
    const auto request = QJsonDocument::fromJson(readRequest(maxIconRequest));
    if (!request.isArray() || request.array().size() > 4096)
        throw std::runtime_error("invalid icon refresh names");
    QSet<QString> names;
    for (const auto value : request.array()) {
        if (!value.isString() || value.toString().size() > 4096 || value.toString().contains(QChar::Null))
            throw std::runtime_error("invalid icon refresh name");
        names.insert(value.toString());
    }

    const auto roots = iconRoots();
    const auto defaults = QIcon::themeSearchPaths();
    auto fallback = QIcon::fallbackSearchPaths();
    QStringList search;
    for (const auto &path : roots) {
        if (QFileInfo(path).fileName() == "pixmaps") {
            if (!fallback.contains(path))
                fallback << path;
        } else {
            search << path;
        }
    }
    if (std::none_of(defaults.begin(), defaults.end(), [](const QString &path) { return path.startsWith('/'); }))
        QIcon::setThemeSearchPaths(search + defaults);
    QIcon::setFallbackSearchPaths(fallback);

    QJsonObject themed;
    qsizetype encodedBytes = 0;
    for (const auto &name : names) {
        QString source;
        if (!name.isEmpty() && !name.startsWith('/') && !name.startsWith("file://")) {
            const auto icon = QIcon::fromTheme(name);
            if (!icon.isNull()) {
                const auto pixmap = icon.pixmap(128, 128);
                if (pixmap.isNull())
                    throw std::runtime_error("cannot render themed icon");
                // Bypass the launcher's stale in-process QIcon cache.
                source = pngData(pixmap);
            }
        }
        encodedBytes += source.size();
        if (encodedBytes > maxIconResponse)
            throw std::runtime_error("icon refresh response exceeds limit");
        themed.insert(name, source);
    }
    const auto frame = QJsonDocument(QJsonObject{{"themed", themed}, {"loose", looseIcons(roots)}})
                           .toJson(QJsonDocument::Compact);
    if (frame.size() > maxIconResponse)
        throw std::runtime_error("icon refresh response exceeds limit");
    publish(frame);
    return 0;
}

struct RootState {
    QMap<QString, QList<qint64>> stamps;
    QSet<QString> watches;
};

RootState rootState(const QString &root)
{
    QSet<QString> paths{root};
    for (const auto &entry : entries(root)) {
        const auto path = entry.filePath();
        if (entry.isDir()) {
            paths.insert(path);
            paths.insert(path + "/index.theme");
            paths.insert(path + "/icon-theme.cache");
        } else if (iconExtensions.contains(entry.suffix())) {
            paths.insert(path);
        }
    }
    RootState result;
    for (const auto &path : paths) {
        struct stat info {};
        if (::stat(QFile::encodeName(path).constData(), &info) == 0) {
            result.stamps.insert(path, {qint64(info.st_dev), qint64(info.st_ino),
                info.st_mtim.tv_sec, info.st_mtim.tv_nsec, info.st_ctim.tv_sec, info.st_ctim.tv_nsec, info.st_size});
            result.watches.insert(path);
        } else if (errno == ENOENT) {
            result.stamps.insert(path, {});
        } else {
            throw fs::filesystem_error("stat icon metadata", QFile::encodeName(path).constData(),
                                       std::error_code(errno, std::generic_category()));
        }
        // Missing export trees become watchable as their ancestors appear.
        auto parent = QFileInfo(path).absolutePath();
        while (parent != "/" && !QFileInfo(parent).isDir())
            parent = QFileInfo(parent).absolutePath();
        result.watches.insert(parent);
    }
    return result;
}

int watchIcons(QCoreApplication &app)
{
    QFileSystemWatcher watcher;
    QTimer debounce;
    QTimer fallback;
    debounce.setSingleShot(true);
    debounce.setInterval(250);
    fallback.setInterval(60000);
    const auto roots = iconRoots();
    QMap<QString, RootState> states;
    QMap<QString, QList<qint64>> previous;
    bool initial = true;
    const auto reconcile = [&] {
        QMap<QString, QList<qint64>> stamps;
        QSet<QString> desired;
        for (const auto &root : roots) {
            try {
                states.insert(root, rootState(root));
            } catch (const fs::filesystem_error &error) {
                std::fprintf(stderr, "harmony launcher media: retain previous icon metadata: %s\n", error.what());
            }
            const auto state = states.constFind(root);
            if (state == states.cend())
                continue;
            for (auto it = state->stamps.cbegin(); it != state->stamps.cend(); ++it)
                stamps.insert(it.key(), it.value());
            desired.unite(state->watches);
        }
        const auto watching = watcher.files() + watcher.directories();
        const QSet<QString> current(watching.begin(), watching.end());
        const auto removed = (current - desired).values();
        const auto added = (desired - current).values();
        if (!removed.isEmpty() && !watcher.removePaths(removed).isEmpty())
            std::fputs("harmony launcher media: could not remove icon watches\n", stderr);
        if (!added.isEmpty() && !watcher.addPaths(added).isEmpty())
            std::fputs("harmony launcher media: could not add icon watches; retrying on reconciliation\n", stderr);
        if (initial || stamps != previous) {
            initial = false;
            previous = std::move(stamps);
            publish("changed");
        }
    };
    QObject::connect(&watcher, &QFileSystemWatcher::fileChanged, &debounce, [&] { debounce.start(); });
    QObject::connect(&watcher, &QFileSystemWatcher::directoryChanged, &debounce, [&] { debounce.start(); });
    const auto reconcileTimer = [&] {
        try {
            reconcile();
        } catch (const std::exception &error) {
            std::fprintf(stderr, "harmony launcher media: %s\n", error.what());
            app.exit(2);
        }
    };
    QObject::connect(&debounce, &QTimer::timeout, &app, reconcileTimer);
    QObject::connect(&fallback, &QTimer::timeout, &app, reconcileTimer);
    reconcile();
    fallback.start();
    return app.exec();
}

QByteArray decodeClipboard(const QString &id, const QDeadlineTimer &deadline)
{
    QProcess process;
    process.setStandardInputFile(QProcess::nullDevice());
    process.setStandardErrorFile(QProcess::nullDevice());
    // Quickshell can cancel the preview worker. Do not leave its decoder
    // behind, including when cancellation races with child startup.
    const auto owner = ::getpid();
    process.setChildProcessModifier([owner] {
        if (::prctl(PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0) != 0 || ::getppid() != owner)
            ::_exit(125);
    });
    process.start("cliphist", {"decode", id}, QIODevice::ReadOnly);
    if (!process.waitForStarted(int(deadline.remainingTime())))
        throw std::runtime_error("could not start clipboard decoder");
    QByteArray data;
    do {
        data += process.readAllStandardOutput();
        if (data.size() > maxImageBytes || deadline.hasExpired())
            throw std::runtime_error("clipboard decode exceeded budget");
        if (process.state() == QProcess::NotRunning)
            break;
        process.waitForReadyRead(int(deadline.remainingTime()));
    } while (true);
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0)
        throw std::runtime_error("clipboard decode failed");
    return data;
}

QByteArray rasterFormat(const QByteArray &data)
{
    if (data.startsWith(QByteArrayLiteral("\x89PNG\r\n\x1a\n")))
        return "png";
    if (data.startsWith(QByteArrayLiteral("\xff\xd8\xff")))
        return "jpeg";
    if (data.startsWith("GIF87a") || data.startsWith("GIF89a"))
        return "gif";
    if (data.startsWith("BM"))
        return "bmp";
    if (data.startsWith(QByteArrayLiteral("II\x2a\x00")) || data.startsWith(QByteArrayLiteral("MM\x00\x2a")))
        return "tiff";
    if (data.startsWith("RIFF") && data.mid(8, 4) == "WEBP")
        return "webp";
    throw std::runtime_error("unsupported preview format");
}

QString thumbnail(const QByteArray &data)
{
    QBuffer input;
    input.setData(data);
    if (!input.open(QIODevice::ReadOnly))
        throw std::runtime_error("cannot open preview buffer");
    QImageReader reader(&input, rasterFormat(data));
    reader.setAutoDetectImageFormat(false);
    const auto size = reader.size();
    if (size.isEmpty() || qint64(size.width()) * size.height() > maxImagePixels)
        throw std::runtime_error("invalid preview dimensions");
    const auto scaled = size.scaled(192, 80, Qt::KeepAspectRatio).expandedTo(QSize(1, 1));
    reader.setScaledSize(scaled);
    const auto image = reader.read();
    if (image.isNull() || image.width() > 192 || image.height() > 80)
        throw std::runtime_error("invalid decoded preview");
    // Strip metadata by painting into a fresh raster before PNG encoding.
    QImage clean(image.size(), QImage::Format_RGBA8888);
    clean.fill(Qt::transparent);
    QPainter painter(&clean);
    if (!painter.isActive())
        throw std::runtime_error("cannot render clipboard preview");
    painter.drawImage(0, 0, image);
    painter.end();
    return pngData(clean);
}

int previewClipboard()
{
    const auto send = [](const char *status, const QJsonArray &rows) {
        publish(QJsonDocument(QJsonObject{{"status", status}, {"rows", rows}}).toJson(QJsonDocument::Compact));
    };
    QStringList ids;
    QSet<QString> seen;
    try {
        const auto request = QJsonDocument::fromJson(readRequest(8193)).object().value("ids");
        if (!request.isArray() || request.toArray().size() > 64)
            throw std::runtime_error("invalid preview IDs");
        for (const auto value : request.toArray()) {
            const auto id = value.toString();
            if (id.isEmpty() || std::any_of(id.begin(), id.end(), [](QChar ch) { return ch < '0' || ch > '9'; }))
                throw std::runtime_error("invalid preview ID");
            if (!seen.contains(id)) {
                seen.insert(id);
                ids << id;
            }
        }
    } catch (const std::runtime_error &) {
        send("error", {});
        return 0;
    }

    QImageReader::setAllocationLimit(64);
    QDeadlineTimer deadline(2000, Qt::PreciseTimer);
    QElapsedTimer publishTimer;
    publishTimer.start();
    QJsonArray rows;
    int failures = 0;
    for (const auto &id : ids) {
        if (deadline.hasExpired())
            break;
        try {
            const auto source = thumbnail(decodeClipboard(id, deadline));
            rows.append(QJsonObject{{"clipboardId", id}, {"thumbnailSource", source}});
        } catch (const std::runtime_error &) {
            ++failures;
            continue;
        }
        if (publishTimer.elapsed() >= 100) {
            send("ok", rows);
            publishTimer.restart();
        }
    }
    if (failures != 0)
        std::fprintf(stderr, "harmony launcher media: clipboard previews unavailable: %d\n", failures);
    send("ok", rows);
    return 0;
}
} // namespace

int main(int argc, char **argv)
{
    try {
        // The watcher may have nothing to write for hours. Tie its lifetime
        // (and that of the other private workers) to the launcher, not stdout.
        const auto parent = ::getppid();
        if (::prctl(PR_SET_PDEATHSIG, SIGTERM, 0, 0, 0) != 0)
            throw std::runtime_error("cannot bind launcher worker lifetime");
        if (parent == 1 || ::getppid() != parent)
            return 0;
        const QByteArray command = argc == 2 ? argv[1] : "";
        if (command == "--refresh-icons") {
            // Use the same platform theme as the launcher, without a window.
            const auto theme = qEnvironmentVariable("QS_ICON_THEME");
            if (!theme.isEmpty())
                QIcon::setThemeName(theme);
            QGuiApplication app(argc, argv);
            return refreshIcons();
        }
        QCoreApplication app(argc, argv);
        if (command == "--watch-icons")
            return watchIcons(app);
        if (command == "--loose-icons") {
            publish(QJsonDocument(looseIcons(iconRoots(), false)).toJson(QJsonDocument::Compact));
            return 0;
        }
        if (command == "--preview-clipboard")
            return previewClipboard();
        if (command == "--search-files" || command == "--search-contents") {
            QByteArray request;
            try {
                request = readRequest(8193);
            } catch (const std::runtime_error &) {
                // The provider returns a typed error for malformed requests.
            }
            publish(QJsonDocument(searchFiles(request, command == "--search-contents")).toJson(QJsonDocument::Compact));
            return 0;
        }
        throw std::runtime_error("unknown launcher provider action");
    } catch (const std::exception &error) {
        std::fprintf(stderr, "harmony launcher media: %s\n", error.what());
        return 2;
    }
}
