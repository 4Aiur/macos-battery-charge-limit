/// Sleep-prevention predicate for the window where the adapter charges towards the limit.
/// Forced discharge keeps the adapter attached while the system reports battery power.
func ShouldPreventSleep(isACPower: Bool?, isDischarging: Bool, needLimit: Bool) -> Bool {
    (isACPower == true || isDischarging) && !needLimit
}
