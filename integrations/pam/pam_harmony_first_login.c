#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <syslog.h>
#include <unistd.h>

#include <security/pam_ext.h>
#include <security/pam_modules.h>

#define MARKER_DIR "harmony-greetd-first-login"
#define PROOF_KEY "pam_harmony_first_login.password"

struct password_proof {
    uid_t uid;
    bool opened;
    char user[];
};

static void cleanup_proof(pam_handle_t *pamh, void *data, int status)
{
    (void)pamh;
    (void)status;
    free(data);
}

static bool clear_proof(pam_handle_t *pamh, int status)
{
    if (status == PAM_NO_MODULE_DATA)
        return true;
    if (status == PAM_SUCCESS)
        status = pam_set_data(pamh, PROOF_KEY, NULL, NULL);
    if (status == PAM_SUCCESS)
        return true;
    pam_syslog(pamh, LOG_ERR, "could not clear password proof: %s",
               pam_strerror(pamh, status));
    return false;
}

static const char *greetd_user(pam_handle_t *pamh)
{
    const void *service;
    const void *user;
    int status = pam_get_item(pamh, PAM_SERVICE, &service);
    if (status != PAM_SUCCESS || !service || strcmp(service, "greetd") != 0 ||
        getuid() != 0 || geteuid() != 0) {
        pam_syslog(pamh, LOG_ERR, "module requires the root greetd PAM service");
        return NULL;
    }

    /* Never start a conversation; the password stack can obtain PAM_USER. */
    status = pam_get_item(pamh, PAM_USER, &user);
    if (status != PAM_SUCCESS) {
        pam_syslog(pamh, LOG_ERR, "could not read PAM_USER: %s",
                   pam_strerror(pamh, status));
        return NULL;
    }
    return user;
}

static bool local_uid(pam_handle_t *pamh, const char *user, uid_t *uid)
{
    if (!user || !*user || strcmp(user, "greeter") == 0)
        return false;

    FILE *file = fopen("/etc/passwd", "re");
    if (!file) {
        pam_syslog(pamh, LOG_ERR, "could not open /etc/passwd: %m");
        return false;
    }

    struct passwd entry;
    struct passwd *result;
    char buffer[16384];
    uid_t local = (uid_t)-1;
    uid_t greeter = (uid_t)-1;
    int error;
    while ((error = fgetpwent_r(file, &entry, buffer, sizeof(buffer), &result)) == 0) {
        if (local == (uid_t)-1 && strcmp(entry.pw_name, user) == 0)
            local = entry.pw_uid;
        if (greeter == (uid_t)-1 && strcmp(entry.pw_name, "greeter") == 0)
            greeter = entry.pw_uid;
    }
    bool read_ok = error == ENOENT && feof(file) && !ferror(file);
    if (!read_ok)
        pam_syslog(pamh, LOG_ERR, "could not read /etc/passwd: %s", strerror(error));
    if (fclose(file) != 0) {
        pam_syslog(pamh, LOG_ERR, "could not close /etc/passwd: %m");
        return false;
    }
    if (!read_ok || local == 0 || local == greeter || local == (uid_t)-1)
        return false;

    /* Require the identity that greetd resolves via NSS to agree with the file. */
    error = getpwnam_r(user, &entry, buffer, sizeof(buffer), &result);
    if (error != 0) {
        pam_syslog(pamh, LOG_ERR, "could not resolve local login account: %s",
                   strerror(error));
        return false;
    }
    if (!result || entry.pw_uid != local) {
        pam_syslog(pamh, LOG_ERR, "login account does not match /etc/passwd in NSS");
        return false;
    }
    error = getpwnam_r("greeter", &entry, buffer, sizeof(buffer), &result);
    if (error != 0) {
        pam_syslog(pamh, LOG_ERR, "could not resolve greeter account: %s", strerror(error));
        return false;
    }
    if (result && entry.pw_uid == local)
        return false;

    *uid = local;
    return true;
}

static bool close_fd(pam_handle_t *pamh, int fd, const char *what)
{
    if (close(fd) == 0)
        return true;
    pam_syslog(pamh, LOG_ERR, "could not close %s: %m", what);
    return false;
}

static bool secure_directory(pam_handle_t *pamh, int fd, const char *path,
                             bool private)
{
    struct stat st;
    if (fstat(fd, &st) != 0) {
        pam_syslog(pamh, LOG_ERR, "could not inspect %s: %m", path);
        return false;
    }
    if (!S_ISDIR(st.st_mode) || st.st_uid != 0 ||
        (private ? (st.st_mode & 07777) != 0700 : (st.st_mode & 0022) != 0)) {
        pam_syslog(pamh, LOG_ERR, "unsafe owner, mode, or type for %s", path);
        return false;
    }
    return true;
}

static int open_marker_directory(pam_handle_t *pamh, bool create)
{
    const int flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
    int run = open("/run", flags);
    if (run < 0) {
        pam_syslog(pamh, LOG_ERR, "could not open /run: %m");
        return -1;
    }

    int dir = -1;
    if (secure_directory(pamh, run, "/run", false)) {
        if (create && mkdirat(run, MARKER_DIR, 0700) != 0 && errno != EEXIST) {
            pam_syslog(pamh, LOG_ERR, "could not create /run/" MARKER_DIR ": %m");
        } else {
            dir = openat(run, MARKER_DIR, flags);
            if (dir < 0 && (create || errno != ENOENT))
                pam_syslog(pamh, LOG_ERR, "could not open /run/" MARKER_DIR ": %m");
        }
    }
    bool closed = close_fd(pamh, run, "/run");
    if (dir >= 0 && (!closed || !secure_directory(pamh, dir, "/run/" MARKER_DIR, true))) {
        close_fd(pamh, dir, MARKER_DIR);
        return -1;
    }
    return dir;
}

static bool access_marker(pam_handle_t *pamh, int dir, const char *name, bool create)
{
    int fd = -1;
    if (create) {
        fd = openat(dir, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
        if (fd < 0 && errno != EEXIST) {
            pam_syslog(pamh, LOG_ERR, "could not create first-login marker: %m");
            return false;
        }
    }
    /* O_PATH lets us inspect a preexisting entry without opening a device or FIFO. */
    if (fd < 0)
        fd = openat(dir, name, O_PATH | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        if (create || errno != ENOENT)
            pam_syslog(pamh, LOG_ERR, "could not open first-login marker: %m");
        return false;
    }

    struct stat st;
    bool valid = false;
    if (fstat(fd, &st) != 0)
        pam_syslog(pamh, LOG_ERR, "could not inspect first-login marker: %m");
    else if (!S_ISREG(st.st_mode) || st.st_uid != 0 || (st.st_mode & 07777) != 0600 ||
             st.st_nlink != 1 || st.st_size != 0)
        pam_syslog(pamh, LOG_ERR, "unsafe owner, mode, or type for first-login marker");
    else
        valid = true;
    return close_fd(pamh, fd, "first-login marker") && valid;
}

static bool marker(pam_handle_t *pamh, uid_t uid, bool create)
{
    char name[sizeof(uintmax_t) * 3 + 1];
    snprintf(name, sizeof(name), "%" PRIuMAX, (uintmax_t)uid);

    int dir = open_marker_directory(pamh, create);
    if (dir < 0)
        return false;
    bool valid = access_marker(pamh, dir, name, create);
    return close_fd(pamh, dir, MARKER_DIR) && valid;
}

static bool record_proof(pam_handle_t *pamh, const char *user, uid_t uid, bool opened)
{
    size_t length = strlen(user) + 1;
    struct password_proof *proof = malloc(sizeof(*proof) + length);
    if (!proof) {
        pam_syslog(pamh, LOG_ERR, "could not allocate password proof: %m");
        return false;
    }
    proof->uid = uid;
    proof->opened = opened;
    memcpy(proof->user, user, length);
    int status = pam_set_data(pamh, PROOF_KEY, proof, cleanup_proof);
    if (status != PAM_SUCCESS) {
        free(proof);
        pam_syslog(pamh, LOG_ERR, "could not save password proof: %s",
                   pam_strerror(pamh, status));
        return false;
    }
    return true;
}

int pam_sm_authenticate(pam_handle_t *pamh, int flags, int argc, const char **argv)
{
    (void)flags;
    bool check = argc == 1 && strcmp(argv[0], "check") == 0;
    bool password = argc == 1 && strcmp(argv[0], "password") == 0;
    const void *data;
    int status = pam_get_data(pamh, PROOF_KEY, &data);
    /* PAM can restart the auth stack on the same handle after a conversation. */
    if (!clear_proof(pamh, status))
        return check ? PAM_AUTH_ERR : PAM_IGNORE;
    if (!check && !password) {
        pam_syslog(pamh, LOG_ERR, "auth invocation requires 'check' or 'password'");
        return PAM_AUTH_ERR;
    }

    const char *user = greetd_user(pamh);
    uid_t uid;
    if (!local_uid(pamh, user, &uid))
        return check ? PAM_AUTH_ERR : PAM_IGNORE;
    if (check)
        return marker(pamh, uid, false) ? PAM_SUCCESS : PAM_AUTH_ERR;

    /* Only a successful password branch may reach this non-authenticating hook. */
    record_proof(pamh, user, uid, false);
    return PAM_IGNORE;
}

static int session(pam_handle_t *pamh, int argc, bool closing)
{
    const void *data;
    int status = pam_get_data(pamh, PROOF_KEY, &data);
    if (status != PAM_SUCCESS) {
        if (status != PAM_NO_MODULE_DATA)
            pam_syslog(pamh, LOG_ERR, "could not read password proof: %s",
                       pam_strerror(pamh, status));
        return PAM_IGNORE;
    }
    const struct password_proof *proof = data;
    if (!proof)
        return PAM_IGNORE;

    if (argc != 0)
        pam_syslog(pamh, LOG_ERR, "session invocation takes no arguments");
    const char *user = argc == 0 && proof->opened == closing ? greetd_user(pamh) : NULL;
    uid_t uid;
    bool matches = user && strcmp(proof->user, user) == 0 &&
                   local_uid(pamh, user, &uid) && proof->uid == uid;
    if (!clear_proof(pamh, status) || !matches)
        return PAM_IGNORE;

    /*
     * greetd 0.10.3 closes the same handle after the session child exits.
     * Opening only stages proof; an abandoned or failed open does not qualify.
     */
    bool done = closing ? marker(pamh, uid, true) : record_proof(pamh, user, uid, true);
    return done ? PAM_SUCCESS : PAM_IGNORE;
}

int pam_sm_open_session(pam_handle_t *pamh, int flags, int argc, const char **argv)
{
    (void)flags;
    (void)argv;
    return session(pamh, argc, false);
}

int pam_sm_close_session(pam_handle_t *pamh, int flags, int argc, const char **argv)
{
    (void)flags;
    (void)argv;
    return session(pamh, argc, true);
}

int pam_sm_setcred(pam_handle_t *pamh, int flags, int argc, const char **argv)
{
    (void)pamh;
    (void)flags;
    (void)argc;
    (void)argv;
    /* No credentials to establish or delete. greetd's greeter worker may
     * call setcred without a preceding authenticate. PAM_IGNORE would take
     * the gate's default jump and propagate IGNORE to greetd in that case. */
    return PAM_SUCCESS;
}
