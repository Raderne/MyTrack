// Date and number words shared by every module. No Flutter imports.

const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Friday, Nov 27"
String dayLabel(DateTime d) => '${weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

/// "Nov 27"
String shortDate(DateTime d) => '${_months[d.month - 1]} ${d.day}';

/// "05"
String pad2(int n) => n.toString().padLeft(2, '0');

/// "1 slip", "3 slips"
String plural(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
