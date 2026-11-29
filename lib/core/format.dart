// Date words shared by every module. No Flutter imports.

const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Friday, Nov 27"
String dayLabel(DateTime d) => '${weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

/// "Nov 27"
String shortDate(DateTime d) => '${_months[d.month - 1]} ${d.day}';
