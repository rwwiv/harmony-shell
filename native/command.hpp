#pragma once

#include <QDeadlineTimer>
#include <QProcess>

#include <csignal>
#include <sys/prctl.h>
#include <unistd.h>

namespace Harmony {
// Quickshell may cancel a request by killing its helper. Tie the direct
// child to that helper even if cancellation races with process startup.
inline bool run(QProcess &child, const QString &program, const QStringList &args, QDeadlineTimer deadline,
                const QByteArray &input = {}, bool newSession = false)
{
    const auto owner = ::getpid();
    child.setChildProcessModifier([owner, newSession] {
        if ((newSession && ::setsid() < 0)
            || ::prctl(PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0) != 0 || ::getppid() != owner)
            ::_exit(125);
    });
    child.start(program, args);
    if (child.waitForStarted(int(deadline.remainingTime()))
        && (input.isEmpty() || child.write(input) == input.size())) {
        child.closeWriteChannel();
        if (child.waitForFinished(int(deadline.remainingTime())))
            return child.exitStatus() == QProcess::NormalExit && child.exitCode() == 0
                && child.bytesToWrite() == 0 && child.error() != QProcess::WriteError;
    }
    if (child.state() != QProcess::NotRunning) {
        child.kill();
        child.waitForFinished(1000);
    }
    return false;
}
} // namespace Harmony
