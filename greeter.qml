//@ pragma IgnoreSystemSettings
import Quickshell
import "login" as Login

// Production entrypoint. Only the dedicated greetd session launches this file.
ShellRoot {
    Login.Shell {}
}
