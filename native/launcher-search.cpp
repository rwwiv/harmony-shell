#include <gio/gio.h>
#include <tinysparql.h>

#include "launcher-search.hpp"

#include <QDir>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLibrary>
#include <QRegularExpression>
#include <QUrl>

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <fcntl.h>
#include <memory>
#include <stdexcept>
#include <sys/stat.h>
#include <unistd.h>

namespace {
constexpr int maxResults = 20;
constexpr int maxShortcutBytes = 64 * 1024;
constexpr auto service = "org.freedesktop.LocalSearch3";
constexpr auto endpoint = "/org/freedesktop/Tracker3/Endpoint";

const QString prefixes = R"(
PREFIX nfo: <http://www.semanticdesktop.org/ontologies/2007/03/22/nfo#>
PREFIX nie: <http://www.semanticdesktop.org/ontologies/2007/01/19/nie#>
PREFIX rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#>
PREFIX tracker: <http://tracker.api.gnome.org/ontology/v3/tracker#>
PREFIX fts: <http://tracker.api.gnome.org/ontology/v3/fts#>
)";

const QString filenameQuery = prefixes + R"(
SELECT DISTINCT ?filename ?uri
WHERE {
    GRAPH tracker:FileSystem {
        ?file a nfo:FileDataObject ;
              nfo:fileName ?filename ;
              nie:url ?uri ;
              nie:dataSource/tracker:available true .
        FILTER (%1)
        FILTER CONTAINS(tracker:case-fold(?filename), tracker:case-fold(~needle))
        FILTER NOT EXISTS { ?file nie:interpretedAs/rdf:type nfo:Folder }
    }
}
ORDER BY DESC(tracker:case-fold(?filename) = tracker:case-fold(~needle))
         DESC(STRSTARTS(tracker:case-fold(?filename), tracker:case-fold(~needle)))
         ?filename ?uri
LIMIT ~limit
)";

const QString contentQuery = prefixes + R"(
SELECT DISTINCT ?filename ?uri
WHERE {
    GRAPH tracker:Documents {
        ?document nie:isStoredAs ?file ; fts:match ~needle .
    }
    GRAPH tracker:FileSystem {
        ?file a nfo:FileDataObject ;
              nfo:fileName ?filename ;
              nie:url ?uri ;
              nie:dataSource/tracker:available true .
        FILTER (%1)
        FILTER NOT EXISTS { ?file nie:interpretedAs/rdf:type nfo:Folder }
    }
}
ORDER BY ?filename ?uri
LIMIT ~limit
)";

template<typename T, auto Free>
struct Deleter {
    void operator()(T *ptr) const { Free(ptr); }
};

template<typename T, auto Free>
using Owned = std::unique_ptr<T, Deleter<T, Free>>;

template<typename T>
using Object = Owned<T, g_object_unref>;

struct Error {
    GError *value = nullptr;
    ~Error() { g_clear_error(&value); }
};

// Indexed search remains optional. Qt and GIO are already shell dependencies,
// but only a request to this provider loads the system's TinySPARQL library.
struct Sparql {
    QLibrary library{"libtinysparql-3.0.so.0"};
    decltype(&tracker_sparql_connection_bus_new) connect = get<decltype(connect)>("tracker_sparql_connection_bus_new");
    decltype(&tracker_sparql_connection_close) close = get<decltype(close)>("tracker_sparql_connection_close");
    decltype(&tracker_sparql_connection_query_statement) statement = get<decltype(statement)>("tracker_sparql_connection_query_statement");
    decltype(&tracker_sparql_statement_bind_string) bindText = get<decltype(bindText)>("tracker_sparql_statement_bind_string");
    decltype(&tracker_sparql_statement_bind_int) bindInt = get<decltype(bindInt)>("tracker_sparql_statement_bind_int");
    decltype(&tracker_sparql_statement_execute) execute = get<decltype(execute)>("tracker_sparql_statement_execute");
    decltype(&tracker_sparql_cursor_next) next = get<decltype(next)>("tracker_sparql_cursor_next");
    decltype(&tracker_sparql_cursor_get_string) text = get<decltype(text)>("tracker_sparql_cursor_get_string");
    decltype(&tracker_sparql_cursor_close) closeCursor = get<decltype(closeCursor)>("tracker_sparql_cursor_close");

    template<typename T>
    T get(const char *symbol)
    {
        const auto entry = library.resolve(symbol);
        if (!entry)
            throw std::runtime_error("TinySPARQL unavailable");
        return reinterpret_cast<T>(entry);
    }
};

QStringList roots()
{
    const auto home = QDir::homePath();
    return {home + "/Documents/", home + "/Downloads/", home + "/Desktop/",
            home + "/Pictures/", home + "/Developer/memory/"};
}

QString contentNeedle(const QString &query)
{
    QStringList terms;
    QString word;
    for (auto ch : query.toUcs4()) {
        if (QChar::isLetterOrNumber(ch)) {
            const auto point = char32_t(ch);
            word += QString::fromUcs4(&point, 1);
        } else if (!word.isEmpty()) {
            terms << QString("\"nie:plainTextContent\":\"%1\"").arg(word);
            word.clear();
        }
    }
    if (!word.isEmpty())
        terms << QString("\"nie:plainTextContent\":\"%1\"").arg(word);
    return terms.join("AND");
}

QJsonObject result(const char *status, const QJsonArray &rows = {})
{
    QJsonObject value{{"status", status}, {"rows", rows}};
    if (QByteArray(status) == "unavailable")
        value.insert("message", "File search is unavailable.");
    else if (QByteArray(status) == "timeout")
        value.insert("message", "File search timed out.");
    else if (QByteArray(status) == "error")
        value.insert("message", "File search failed.");
    return value;
}

QJsonObject failed(const char *operation, const GError *error, const char *fallback = "error")
{
    // Native diagnostic strings can contain the query and file paths.
    auto status = fallback;
    if (g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_NAME_HAS_NO_OWNER))
        status = "unavailable";
    if (g_error_matches(error, G_IO_ERROR, G_IO_ERROR_TIMED_OUT)
        || g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_TIMEOUT)
        || g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_NO_REPLY))
        status = "timeout";
    std::fprintf(stderr, "file-search: operation=%s code=%d\n", operation, error ? error->code : 0);
    return result(status);
}

QString localPath(const QByteArray &uri, const QStringList &scope)
{
    if (!uri.startsWith("file:///") || uri.contains('?') || uri.contains('#'))
        return {};
    for (auto ch : uri) {
        if (static_cast<unsigned char>(ch) <= 32 || ch == 127)
            return {};
    }
    Owned<char, g_free> unescaped(g_uri_unescape_string(uri.constData() + 7, nullptr));
    if (!unescaped || !g_utf8_validate(unescaped.get(), -1, nullptr))
        return {};
    const auto path = QString::fromUtf8(unescaped.get());
    if (!path.startsWith('/') || path.startsWith("//"))
        return {};
    for (const auto &part : path.sliced(1).split('/')) {
        if (part.isEmpty() || part == "." || part == "..")
            return {};
    }
    if (std::none_of(scope.begin(), scope.end(), [&](const QString &root) { return path.startsWith(root); }))
        return {};
    gchar *host = nullptr;
    Owned<char, g_free> native(g_filename_from_uri(uri.constData(), &host, nullptr));
    Owned<char, g_free> hostname(host);
    if (!native || (hostname && *hostname) || QByteArray(native.get()) != unescaped.get())
        return {};
    return path;
}

bool iconName(const QString &name)
{
    static const QRegularExpression pattern("\\A[A-Za-z0-9_.+-]{1,128}\\z");
    return pattern.match(name).hasMatch();
}

QString shortcutBadge(const QByteArray &path)
{
    const int fd = ::open(path.constData(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0)
        return {};
    struct stat info {};
    QByteArray data;
    if (::fstat(fd, &info) == 0 && S_ISREG(info.st_mode) && info.st_size <= maxShortcutBytes) {
        char buffer[4096];
        while (data.size() <= maxShortcutBytes) {
            const auto n = ::read(fd, buffer, std::min(qsizetype(sizeof buffer), maxShortcutBytes + 1 - data.size()));
            if (n < 0 && errno == EINTR)
                continue;
            if (n <= 0)
                break;
            data.append(buffer, n);
        }
    }
    ::close(fd);
    if (data.isEmpty() || data.size() > maxShortcutBytes || !g_utf8_validate(data.constData(), data.size(), nullptr))
        return {};
    Owned<GKeyFile, g_key_file_unref> entry(g_key_file_new());
    if (!g_key_file_load_from_data(entry.get(), data.constData(), data.size(), G_KEY_FILE_NONE, nullptr))
        return {};
    Owned<char, g_free> icon(g_key_file_get_string(entry.get(), "Desktop Entry", "Icon", nullptr));
    const auto name = QString::fromUtf8(icon.get());
    return iconName(name) ? name : QString();
}

QString badge(const QString &path, QHash<QByteArray, QString> &cache)
{
    const auto filename = path.toUtf8();
    if (path.endsWith(".desktop"))
        return shortcutBadge(filename);
    gboolean uncertain = false;
    Owned<char, g_free> type(g_content_type_guess(filename.constData(), nullptr, 0, &uncertain));
    if (!type || uncertain)
        return {};
    const QByteArray key(type.get());
    if (auto entry = cache.constFind(key); entry != cache.cend())
        return *entry;
    Object<GAppInfo> app(g_app_info_get_default_for_type(type.get(), false));
    const auto icon = app ? g_app_info_get_icon(app.get()) : nullptr;
    QString name;
    if (icon && G_IS_THEMED_ICON(icon)) {
        for (auto names = g_themed_icon_get_names(G_THEMED_ICON(icon)); *names; ++names) {
            name = QString::fromUtf8(*names);
            if (iconName(name))
                break;
            name.clear();
        }
    }
    cache.insert(key, name);
    return name;
}

QJsonObject query(Sparql &api, const QString &needle, bool content, GDBusConnection *bus, const char *owner)
{
    Error error;
    Object<TrackerSparqlConnection> connection(api.connect(owner, endpoint, bus, &error.value));
    if (!connection)
        return failed("connect-sparql", error.value);
    const auto scope = roots();
    QStringList filters;
    for (qsizetype i = 0; i < scope.size(); ++i)
        filters << QString("STRSTARTS(STR(?uri), ~root%1)").arg(i);
    const auto statement = (content ? contentQuery : filenameQuery).arg(filters.join(" || ")).toUtf8();
    Object<TrackerSparqlStatement> prepared(api.statement(connection.get(), statement.constData(), nullptr, &error.value));
    if (!prepared) {
        api.close(connection.get());
        return failed("prepare-query", error.value);
    }
    api.bindText(prepared.get(), "needle", needle.toUtf8().constData());
    for (qsizetype i = 0; i < scope.size(); ++i)
        api.bindText(prepared.get(), ("root" + QByteArray::number(i)).constData(), QUrl::fromLocalFile(scope[i]).toEncoded().constData());
    api.bindInt(prepared.get(), "limit", maxResults);
    QJsonArray rows;
    QHash<QByteArray, QString> handlers;
    {
        Object<TrackerSparqlCursor> cursor(api.execute(prepared.get(), nullptr, &error.value));
        if (cursor) {
            for (int i = 0; i < maxResults && api.next(cursor.get(), nullptr, &error.value); ++i) {
                glong nameLen = 0, uriLen = 0;
                const auto name = api.text(cursor.get(), 0, &nameLen);
                const auto uri = api.text(cursor.get(), 1, &uriLen);
                if (!name || nameLen <= 0 || nameLen > 65536 || !g_utf8_validate(name, nameLen, nullptr)
                    || !uri || uriLen <= 0 || uriLen > 65536)
                    continue;
                const QByteArray encoded(uri, uriLen);
                const auto path = localPath(encoded, scope);
                if (!path.isEmpty())
                    rows.append(QJsonObject{{"name", QString::fromUtf8(name, nameLen)}, {"path", path},
                                            {"uri", QString::fromUtf8(encoded)}, {"badge", badge(path, handlers)}});
            }
            api.closeCursor(cursor.get());
        }
    }
    prepared.reset();
    api.close(connection.get());
    if (error.value)
        return failed("query", error.value);
    return result("ok", rows);
}
} // namespace

QJsonObject searchFiles(const QByteArray &request, bool content)
{
    const auto value = QJsonDocument::fromJson(request).object().value("query");
    if (!value.isString() || value.toString().contains(QChar::Null) || value.toString().toUcs4().size() > 512)
        return result("error");
    const auto text = value.toString();
    const auto needle = content ? contentNeedle(text) : text;
    if (text.trimmed().toUcs4().size() < 2 || needle.isEmpty())
        return result("ok");
    const auto address = qgetenv("DBUS_SESSION_BUS_ADDRESS");
    if (!address.startsWith("unix:") || address.contains(';'))
        return result("unavailable");

    // GLib or TinySPARQL warnings can include the request. Emit only
    // classified diagnostics and keep the response pipe machine-readable.
    g_log_set_writer_func([](GLogLevelFlags, const GLogField *, gsize, gpointer) {
        return G_LOG_WRITER_HANDLED;
    }, nullptr, nullptr);
    try {
        Sparql api;
        Error error;
        Object<GDBusConnection> bus(g_dbus_connection_new_for_address_sync(address.constData(),
            GDBusConnectionFlags(G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT | G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION),
            nullptr, nullptr, &error.value));
        if (!bus)
            return failed("connect-bus", error.value, "unavailable");
        g_dbus_connection_set_exit_on_close(bus.get(), false);
        Owned<GVariant, g_variant_unref> response(g_dbus_connection_call_sync(bus.get(),
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner",
            g_variant_new("(s)", service), G_VARIANT_TYPE("(s)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, 250,
            nullptr, &error.value));
        if (!response)
            return failed("get-owner", error.value);
        const gchar *owner = nullptr;
        g_variant_get(response.get(), "(&s)", &owner);
        if (!g_dbus_is_unique_name(owner))
            return failed("get-owner", nullptr);
        const auto outcome = query(api, needle, content, bus.get(), owner);
        if (!g_dbus_connection_close_sync(bus.get(), nullptr, &error.value))
            return failed("close-bus", error.value);
        return outcome;
    } catch (const std::runtime_error &) {
        return failed("load-tinysparql", nullptr, "unavailable");
    }
}
