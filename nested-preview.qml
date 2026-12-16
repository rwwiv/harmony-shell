import Quickshell
import "dev/preview" as Preview

// Source-only, fake-backed greeter inside the dedicated preview compositor.
ShellRoot {
    Preview.NestedShell {}
}
