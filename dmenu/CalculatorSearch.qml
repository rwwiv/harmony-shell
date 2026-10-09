import QtQuick

QueryProvider {
    command: ["harmony-launcher", "--calculate"]
    operationName: "calculator"
    debounceMs: 60
    minimumLength: 1
    maximumResults: 1
    acceptedStatuses: ["ok", "invalid", "unavailable", "timeout", "error"]
    rowIsValid: row => row !== null && typeof row.value === "string" && row.value.length > 0 && row.value.length <= 4096 && !/[\r\n\u0000]/.test(row.value)
}
