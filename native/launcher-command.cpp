#include <QCoreApplication>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <stdexcept>

#include "command.hpp"

namespace {
using Harmony::run;

void handoff(const QString &action, const QString &target, bool uwsm)
{
    QStringList args{"systemd-cat", "--identifier=harmony-launcher", "--"};
    if (action == "--launch-app") {
        if (target.isEmpty() || target.startsWith('-') || target.contains('/') || target.contains('\\'))
            throw std::runtime_error("invalid desktop ID");
        for (QChar c : target)
            if (c.unicode() < 32 || c.unicode() == 127)
                throw std::runtime_error("invalid desktop ID");
        args << "gtk-launch" << "--" << target;
    } else {
        if (!target.startsWith('/'))
            throw std::runtime_error("invalid file path");
        args << "gio" << "open" << "--" << QString::fromUtf8(QUrl::fromLocalFile(target).toEncoded());
    }

    // The launched app must outlive a restart of the shell service.
    const bool useUwsm = uwsm && !QStandardPaths::findExecutable("uwsm-app").isEmpty();
    const QStringList scope = useUwsm
        ? QStringList{"-t", "scope", "--"}
        : QStringList{"--user", "--scope", "--quiet", "--collect", "--slice=app.slice",
                      "--property=PartOf=graphical-session.target", "--"};
    QProcess child;
    child.setProcessChannelMode(QProcess::ForwardedChannels);
    if (!run(child, useUwsm ? "uwsm-app" : "systemd-run", scope + args, QDeadlineTimer(15000), {}, true))
        throw std::runtime_error("launch handoff failed or timed out; check journalctl --user -t harmony-launcher before retrying");
}

void copyClipboard(const QString &id)
{
    if (!QRegularExpression(R"(\A[0-9]+\z)").match(id).hasMatch())
        throw std::runtime_error("invalid clipboard entry ID");
    // Don't replace the selection until cliphist has decoded the entire entry.
    QProcess decoder, copy;
    if (!run(decoder, "cliphist", {"decode", id}, QDeadlineTimer(5000)))
        throw std::runtime_error("clipboard decode failed");
    if (!run(copy, "wl-copy", {}, QDeadlineTimer(5000), decoder.readAllStandardOutput()))
        throw std::runtime_error("clipboard copy failed");
}

QString expression(QString text)
{
    if (text.size() > 1024 || text.toUcs4().size() > 512)
        return {};
    text.replace(u'×', '*').replace(u'÷', '/').replace(u'−', '-').replace(u'→', "->");
    const QRegularExpression token(
        R"(\G(?: +|(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?|(°[CF]?|[_\p{L}\p{Nl}\p{No}][_\p{L}\p{N}]*)|->|[+*/^%(),!-]))");
    const QStringList functions = QStringLiteral("sqrt cbrt sin cos tan asin acos atan atan2 ln log log10 log2 exp abs floor ceil round min max to").split(' ');
    const QStringList declarations{"use", "let", "fn", "unit", "struct"};
    QStringList tokens;
    bool forbiddenCall = false;
    qsizetype conversion = -1;
    int depth = 0;
    for (qsizetype offset = 0; offset < text.size();) {
        const auto match = token.match(text, offset);
        if (!match.hasMatch())
            return {};
        offset = match.capturedEnd();
        const QString word = match.captured();
        if (word.startsWith(' '))
            continue;
        if (declarations.contains(word) || (word == "(" && forbiddenCall))
            return {};
        forbiddenCall = word == ")" || (match.hasCaptured(1) && !functions.contains(word));
        if (word == "(")
            ++depth;
        if (word == ")" && --depth < 0)
            return {};
        if (word == "to" || word == "->") {
            if (conversion >= 0 || depth || tokens.isEmpty())
                return {};
            conversion = tokens.size();
        }
        tokens << word;
    }
    if (depth)
        return {};
    if (conversion < 0)
        return tokens.join(' ');
    const QString target = tokens.mid(conversion + 1).join(' ');
    if (target.isEmpty())
        return {};
    // Ordinary conversions must target quantities, not callable values.
    const QStringList temperatures{"°C", "°F", "celsius", "fahrenheit", "degree_celsius", "degree_fahrenheit"};
    return tokens.first(conversion).join(' ') + " -> "
        + (temperatures.contains(target) ? target : "(1 * (" + target + "))");
}

QJsonObject result(const QString &status, const char *reason = nullptr)
{
    QJsonObject reply{{"status", status}, {"rows", QJsonArray{}}};
    if (reason)
        std::fprintf(stderr, "calculator: operation=%s\n", reason);
    if (status == "unavailable")
        reply["message"] = "Calculator is unavailable.";
    else if (status == "timeout")
        reply["message"] = "Calculation timed out.";
    else if (status == "error")
        reply["message"] = "Calculation failed.";
    return reply;
}

QJsonObject calculate(const QString &directory)
{
    QFile input;
    if (!input.open(stdin, QIODevice::ReadOnly))
        return result("error", "stdin");
    const auto frame = input.readLine(8194);
    const auto query = QJsonDocument::fromJson(frame).object().value("query");
    if (frame.size() > 8193 || !frame.endsWith('\n') || !frame.isValidUtf8() || !query.isString())
        return {{"status", "error"}, {"rows", QJsonArray{}}, {"message", "Invalid calculation request."}};
    const auto expr = expression(query.toString());
    if (expr.isEmpty())
        return result("invalid");

    // This is a packaged profile, not user configuration. Reject any extra
    // settings, including ones that could enable exchange-rate downloads.
    constexpr char profile[] = "[exchange-rates]\nfetching-policy = 'never'\n\n"
                               "[formatting]\nsignificant-digits = 12\ndigit-separator = ''\n";
    QFile config(directory + "/numbat/config.toml");
    if (!directory.startsWith('/') || !config.open(QIODevice::ReadOnly) || config.read(sizeof profile) != profile)
        return result("unavailable", "offline-profile");

    QProcess child;
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("XDG_CONFIG_HOME", directory);
    child.setProcessEnvironment(env);
    child.setWorkingDirectory(directory);
    child.setStandardErrorFile(QProcess::nullDevice());
    bool overflow = false;
    QObject::connect(&child, &QProcess::readyReadStandardOutput, [&] {
        if (child.bytesAvailable() > 4096) {
            overflow = true;
            child.kill();
        }
    });
    const QStringList args{"--no-init", "--color", "never", "--pretty-print", "never",
                           "--intro-banner", "off", "/dev/stdin"};
    const QDeadlineTimer deadline(750);
    const bool ok = run(child, "numbat", args, deadline, expr.toUtf8());
    if (overflow)
        return result("error", "result-size");
    if (!ok) {
        if (child.error() == QProcess::FailedToStart)
            return result("unavailable", "executable-missing");
        if (deadline.hasExpired())
            return result("timeout", "evaluate-timeout");
        if (child.exitStatus() == QProcess::NormalExit && child.exitCode() == 1)
            return result("invalid");
        return result("error", "evaluate-exit");
    }
    auto output = child.readAllStandardOutput();
    if (output.endsWith('\n'))
        output.chop(1);
    const QString value = QString::fromUtf8(output);
    if (!output.isValidUtf8() || value.contains(QRegularExpression(R"([\p{C}\p{Zl}\p{Zp}])")))
        return result("error", "result-format");
    const QRegularExpression nonfinite(R"(∞|\b(?:nan|inf|infinity)\b)",
        QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    if (value.contains(nonfinite) || !value.contains(QRegularExpression(R"(^[+−-]?(?:[0-9]|\.[0-9]))")))
        return result("invalid");
    return {{"status", "ok"}, {"rows", QJsonArray{QJsonObject{{"value", value}}}}};
}

void serve(const QString &quickshell, const QString &root)
{
    if (!quickshell.startsWith('/') || !root.startsWith('/'))
        throw std::runtime_error("launcher requires absolute executable and config paths");
    QProcess media;
    QJsonObject icons;
    QJsonDocument index;
    if (run(media, QCoreApplication::applicationDirPath() + "/harmony-launcher-media", {"--loose-icons"}, QDeadlineTimer(2000)))
        index = QJsonDocument::fromJson(media.readAllStandardOutput());
    if (index.isObject())
        icons = index.object();
    else
        std::fprintf(stderr, "harmony-launcher: icon preload failed; watcher will retry\n");
    const QJsonObject palette{{"base", "#1C1917"}, {"text", "#888F94"}, {"border", "#B4BDC3"}, {"selected-text", "#E0E0E0"}};
    QJsonObject bootstrap{{"looseIcons", icons}, {"palette", palette}};
    auto payload = QJsonDocument(bootstrap).toJson(QJsonDocument::Compact);
    if (payload.size() > 120 * 1024) {
        std::fprintf(stderr, "harmony-launcher: icon preload too large; deferring to watcher\n");
        bootstrap["looseIcons"] = QJsonObject{};
        payload = QJsonDocument(bootstrap).toJson(QJsonDocument::Compact);
    }
    auto theme = qgetenv("QS_ICON_THEME");
    if (theme.isEmpty()) {
        QFile file(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                   + "/harmony/current/theme/icons.theme");
        if (file.open(QIODevice::ReadOnly))
            theme = file.readAll().trimmed();
        if (theme.isEmpty() || !theme.isValidUtf8() || theme.contains('\0')) {
            std::fprintf(stderr, "harmony-launcher: cannot read icon theme, using hicolor\n");
            theme = "hicolor";
        }
    }
    if (!qputenv("QS_ICON_THEME", theme) || !qputenv("QS_LAUNCHER_REQUEST", payload))
        throw std::runtime_error("cannot set launcher environment");
    const auto binary = QFile::encodeName(quickshell);
    const auto entry = QFile::encodeName(root + "/dmenu/Launcher.qml");
    ::execl(binary.constData(), binary.constData(), "--no-duplicate", "--path", entry.constData(), nullptr);
    throw std::runtime_error(std::strerror(errno));
}
} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    auto args = app.arguments().mid(1);
    const bool uwsm = args.value(0) == "--uwsm";
    if (uwsm)
        args.removeFirst();
    try {
        if (args.size() == 3 && args[0] == "--serve")
            serve(args[1], args[2]);
        if (args.size() != 2)
            throw std::runtime_error("expected action and target");
        if (args[0] == "--calculate") {
            const auto reply = QJsonDocument(calculate(args[1])).toJson(QJsonDocument::Compact);
            if (std::puts(reply.constData()) < 0 || std::fflush(stdout) != 0)
                throw std::runtime_error("cannot write calculation result");
            return 0;
        }
        if (args[0] == "--copy-clipboard")
            copyClipboard(args[1]);
        else if (args[0] == "--launch-app" || args[0] == "--open-file")
            handoff(args[0], args[1], uwsm);
        else
            throw std::runtime_error("unknown launcher action");
        return 0;
    } catch (const std::exception &error) {
        std::fprintf(stderr, "harmony launcher: %s\n", error.what());
        return 2;
    }
}
