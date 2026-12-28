use nushell.nu *
def main [--test, --restore] {
    rustyfiles update --test=$test --restore=$restore
}
