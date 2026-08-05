abstract final class DueDateFormat {
  static String? format(DateTime? due, {DateTime? now}) {
    if (due == null) return null;
    final clock = now ?? DateTime.now();
    final startToday = DateTime(clock.year, clock.month, clock.day);
    final startDue = DateTime(due.year, due.month, due.day);
    final time = _formatTime(due);

    if (startDue == startToday) {
      return 'Today at $time';
    }
    if (startDue == startToday.add(const Duration(days: 1))) {
      return 'Tomorrow at $time';
    }
    if (startDue == startToday.subtract(const Duration(days: 1))) {
      return 'Yesterday at $time';
    }

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[due.month - 1]} ${due.day} at $time';
  }

  static String _formatTime(DateTime due) {
    final hour = due.hour;
    final minute = due.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$h12:$minute $period';
  }
}
