#define _POSIX_C_SOURCE 200809L

#include <pwd.h>
#include <security/pam_appl.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <systemd/sd-bus.h>
#include <unistd.h>

enum { AUTHENTICATED = 0, REJECTED = 1, UNAVAILABLE = 2, SLEEP_CHECK_FAILED = 3 };
static const char service[] = "harmony-lock-fingerprint";

static int conversation(int count, const struct pam_message **messages,
                        struct pam_response **reply, void *data)
{
    (void)data;
    if (count <= 0 || count > PAM_MAX_NUM_MSG)
        return PAM_CONV_ERR;

    // The worker never accepts text responses. Encode messages as one line
    // each so PAM text cannot be mistaken for a second protocol message.
    for (int i = 0; i < count; i++) {
        if (messages[i]->msg_style != PAM_TEXT_INFO && messages[i]->msg_style != PAM_ERROR_MSG)
            return PAM_CONV_ERR;
    }
    for (int i = 0; i < count; i++) {
        const unsigned char *text = (const unsigned char *)messages[i]->msg;
        if (printf("%s", messages[i]->msg_style == PAM_ERROR_MSG ? "error " : "info ") < 0)
            return PAM_CONV_ERR;
        for (size_t j = 0; text && text[j] && j < 1024; j++) {
            if (printf("%%%02X", (unsigned int)text[j]) < 0)
                return PAM_CONV_ERR;
        }
        if (puts("") == EOF || fflush(stdout) == EOF)
            return PAM_CONV_ERR;
    }
    *reply = calloc((size_t)count, sizeof(**reply));
    return *reply ? PAM_SUCCESS : PAM_BUF_ERR;
}

static bool sleep_not_pending(void)
{
    sd_bus *bus = NULL;
    sd_bus_error error = SD_BUS_ERROR_NULL;
    int preparing = 0;
    int result = sd_bus_open_system(&bus);
    if (result >= 0)
        result = sd_bus_set_method_call_timeout(bus, 1000000);
    if (result >= 0)
        result = sd_bus_get_property_trivial(bus, "org.freedesktop.login1", "/org/freedesktop/login1",
                                             "org.freedesktop.login1.Manager", "PreparingForSleep",
                                             &error, 'b', &preparing);
    if (result < 0 || preparing)
        fprintf(stderr, "fingerprint sleep check: %s\n",
                preparing ? "sleep already pending" : strerror(-result));
    sd_bus_error_free(&error);
    sd_bus_unref(bus);
    return result >= 0 && !preparing;
}

int main(void)
{
    sigset_t signals;
    sigset_t pending;
    sigemptyset(&signals);
    sigaddset(&signals, SIGINT);
    // pam_fprintd consumes SIGINT with signalfd and releases its device on
    // cancellation. The signal must stay blocked throughout authentication.
    struct sigaction cancel = {.sa_handler = SIG_DFL};
    struct sigaction ignore = {.sa_handler = SIG_IGN};
    sigemptyset(&cancel.sa_mask);
    sigemptyset(&ignore.sa_mask);
    if (sigprocmask(SIG_BLOCK, &signals, NULL) < 0 || sigaction(SIGINT, &cancel, NULL) < 0
        || sigaction(SIGPIPE, &ignore, NULL) < 0) {
        perror("fingerprint cancellation setup");
        return UNAVAILABLE;
    }

    uid_t uid = getuid();
    struct stat policy;
    if (uid == 0 || uid != geteuid()
        || lstat("/etc/pam.d/harmony-lock-fingerprint", &policy) < 0
        || !S_ISREG(policy.st_mode) || policy.st_uid != 0 || (policy.st_mode & 022)) {
        fputs("fingerprint requires the installed root-owned locker PAM profile and a desktop user\n", stderr);
        return UNAVAILABLE;
    }
    const struct passwd *user = getpwuid(uid);
    char *username = user ? strdup(user->pw_name) : NULL;
    if (!username) {
        fputs("fingerprint could not resolve the desktop user\n", stderr);
        return UNAVAILABLE;
    }

    if (!sleep_not_pending()) {
        free(username);
        return SLEEP_CHECK_FAILED;
    }
    if (sigpending(&pending) < 0 || sigismember(&pending, SIGINT)) {
        free(username);
        return UNAVAILABLE;
    }

    const struct pam_conv conv = {conversation, NULL};
    pam_handle_t *handle = NULL;
    int result = pam_start(service, username, &conv, &handle);
    free(username);
    if (result == PAM_SUCCESS) {
        result = pam_authenticate(handle, 0);
        if (pam_end(handle, result) != PAM_SUCCESS) {
            fputs("fingerprint PAM cleanup failed\n", stderr);
            result = PAM_SYSTEM_ERR;
        }
    } else {
        fprintf(stderr, "fingerprint PAM startup failed (%d)\n", result);
    }
    if (result == PAM_SUCCESS)
        return AUTHENTICATED;
    if (result == PAM_AUTH_ERR || result == PAM_MAXTRIES)
        return REJECTED;
    return UNAVAILABLE;
}
