#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStringDecoder>
#include <QTemporaryFile>

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <stdexcept>

#include "command.hpp"

namespace {
[[noreturn]] void fail(const QString &message)
{
    throw std::runtime_error(message.toStdString());
}

QByteArray output(const QString &name, const QStringList &args, int timeout)
{
    constexpr qsizetype limit = 2 * 1024 * 1024;
    QProcess child;
    QByteArray errors;
    bool overflow = false;
    const auto checkSize = [&] {
        if (child.bytesAvailable() > limit || errors.size() > limit) {
            overflow = true;
            child.kill();
        }
    };
    QObject::connect(&child, &QProcess::readyReadStandardOutput, checkSize);
    QObject::connect(&child, &QProcess::readyReadStandardError, [&] {
        errors += child.readAllStandardError();
        checkSize();
    });
    const QDeadlineTimer deadline(timeout);
    const bool ok = Harmony::run(child, name, args, deadline);
    if (overflow)
        fail(name + ": output exceeds limit");
    if (!ok) {
        if (deadline.hasExpired())
            fail(name + ": timed out");
        const auto detail = child.exitStatus() == QProcess::NormalExit && child.exitCode()
            ? "exit status " + QString::number(child.exitCode()) : child.errorString();
        fail(name + ": " + detail + " " + QString::fromUtf8(errors.right(400)).trimmed());
    }
    return child.readAllStandardOutput();
}

void atomicWrite(const QString &path, const QByteArray &data)
{
    const auto dir = QFileInfo(path).absolutePath();
    if (!QDir().mkpath(dir))
        fail("cannot create directory " + dir);
    // Replace the entry itself, not the target of an existing symlink.
    QTemporaryFile file(dir + "/.harmony-theme-XXXXXX");
    if (!file.open() || file.write(data) != data.size() || !file.flush())
        fail(path + ": " + file.errorString());
    if (::fsync(file.handle()) != 0)
        fail(path + ": " + std::strerror(errno));
    const auto temporary = file.fileName();
    file.close();
    if (file.error() != QFileDevice::NoError)
        fail(path + ": " + file.errorString());
    if (::rename(QFile::encodeName(temporary), QFile::encodeName(path)) != 0)
        fail(path + ": " + std::strerror(errno));
    file.setAutoRemove(false);
}

QString gtkDarkSettings(const QString &text, bool dark)
{
    const QString key = "gtk-application-prefer-dark-theme";
    const auto setting = key + (dark ? "=true\n" : "=false\n");
    qsizetype settings = -1;
    for (qsizetype start = 0; start < text.size();) {
        const auto end = text.indexOf('\n', start);
        const auto next = end < 0 ? text.size() : end + 1;
        const auto line = text.mid(start, next - start).trimmed();
        if (settings < 0) {
            if (line == "[Settings]")
                settings = next;
        } else {
            if (line.startsWith('['))
                break;
            if (line.section('=', 0, 0).trimmed() == key)
                return text.left(start) + setting + text.mid(next);
        }
        start = next;
    }
    if (settings < 0)
        return text + (text.isEmpty() || text.endsWith('\n') ? "" : "\n") + "[Settings]\n" + setting;
    const auto before = text.left(settings);
    return before + (before.endsWith('\n') ? "" : "\n") + setting + text.mid(settings);
}

void applyGtkPreference(const QString &path, bool dark)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) && file.exists())
        fail(path + ": " + file.errorString());
    const auto data = file.isOpen() ? file.readAll() : QByteArray{};
    if (file.isOpen() && file.error() != QFileDevice::NoError)
        fail(path + ": " + file.errorString());
    if (!data.isValidUtf8())
        fail("invalid UTF-8 in GTK settings");
    QStringDecoder decoder(QStringDecoder::Utf8, QStringDecoder::Flag::ConvertInitialBom);
    QString text = decoder(data);
    text.replace("\r\n", "\n").replace('\r', '\n');
    const auto updated = gtkDarkSettings(text, dark);
    if (updated != text)
        atomicWrite(path, updated.toUtf8());
}

QByteArray gsettings(const QString &operation, const QString &key, const QStringList &args = {})
{
    return output("gsettings", QStringList{operation, "org.gnome.desktop.interface", key} + args, 5000);
}

void applyIconTheme(const QString &config, bool dark)
{
    QFile file(config + "/harmony/current/theme/icons.theme");
    const auto data = file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray{};
    QString name;
    if (data.isValidUtf8() && !data.contains('\0'))
        name = QString::fromUtf8(data).trimmed();
    if (name.isEmpty()) {
        name = QString::fromUtf8(gsettings("get", "icon-theme")).trimmed();
        name.remove(QRegularExpression(R"(\A'+|'+\z)"));
    }
    if (name.endsWith("-dark"))
        name.chop(5);
    if (dark) {
        const QStringList roots{QDir::homePath() + "/.local/share/icons", QDir::homePath() + "/.icons",
                                "/usr/local/share/icons", "/usr/share/icons"};
        for (const auto &root : roots) {
            if (QFileInfo(root + "/" + name + "-dark/index.theme").isFile()) {
                name += "-dark";
                break;
            }
        }
    }
    gsettings("set", "icon-theme", {name});
}

void apply(const QString &mode)
{
    const auto config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const bool dark = mode == "dark";
    QStringList errors;
    const auto step = [&](const QString &name, const auto &action) {
        try {
            action();
        } catch (const std::runtime_error &error) {
            errors << mode + " " + name + ": " + QString::fromUtf8(error.what());
        }
    };
    step("gtk-dark-preference", [&] { applyGtkPreference(config + "/gtk-3.0/settings.ini", dark); });
    step("gtk-theme", [&] { gsettings("set", "gtk-theme", {dark ? "Adwaita-dark" : "Adwaita"}); });
    step("icon-theme", [&] { applyIconTheme(config, dark); });
    if (!errors.isEmpty())
        fail(errors.join('\n'));
}

QJsonObject tone(const QString &color, const QString &foreground)
{
    static const QRegularExpression hex(R"(\A#[0-9A-Fa-f]{6}\z)");
    if (!hex.match(color).hasMatch() || !hex.match(foreground).hasMatch())
        fail("matugen output lacks a valid tone");
    return {{"color", color}, {"foreground", foreground}};
}

void accent(const QString &image, const QString &path)
{
    if (!QFileInfo(image).isFile())
        fail("no such image: " + image);
    const auto data = output("matugen", {"image", image, "--dry-run", "--json", "hex", "--quiet",
                                         "--prefer", "saturation", "--type", "scheme-tonal-spot"}, 20000);
    const auto doc = QJsonDocument::fromJson(data);
    if (!doc.isObject())
        fail("invalid matugen JSON");
    const auto colors = doc["colors"];
    const auto primary = doc["palettes"]["primary"].toObject();
    const auto color = [&](const QString &key) { return primary.value(key)["color"].toString(); };
    QJsonObject material;
    for (const auto &mode : {QString("dark"), QString("light")})
        material.insert(mode, tone(colors["primary"][mode]["color"].toString(),
                                   colors["on_primary"][mode]["color"].toString()));
    const QJsonObject zenbones{{"dark", tone(color("70"), color("10"))},
                              {"light", tone(color("40"), "#F0EDEC")}};
    QJsonObject tones;
    for (auto it = primary.begin(); it != primary.end(); ++it) {
        bool valid;
        const int number = it.key().toInt(&valid);
        if (!valid || number < 0 || number > 100)
            fail("matugen output contains invalid primary tone");
        tones.insert(it.key(), tone(color(it.key()), color(number >= 50 ? "0" : "100")));
    }
    const QJsonObject result{{"image", image}, {"material", material}, {"zenbones", zenbones}, {"primary", tones}};
    atomicWrite(path, QJsonDocument(result).toJson(QJsonDocument::Compact) + '\n');
}
} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    try {
        if (qEnvironmentVariableIsEmpty("HOME"))
            fail("$HOME is not defined");
        if (args.size() == 3 && args[1] == "apply" && (args[2] == "light" || args[2] == "dark"))
            apply(args[2]);
        else if ((args.size() == 3 || (args.size() == 5 && args[3] == "--out")) && args[1] == "accent")
            accent(args[2], args.size() == 5 ? args[4]
                : QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/harmony/dynamic-accent.json");
        else {
            std::fprintf(stderr, "usage: harmony-theme apply {light|dark} | accent IMAGE [--out PATH]\n");
            return 2;
        }
    } catch (const std::runtime_error &error) {
        std::fprintf(stderr, "harmony-theme: %s\n", error.what());
        return 1;
    }
    return 0;
}
