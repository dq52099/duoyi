import '../models/diary_entry.dart';
import 'i18n.dart';
import 'i18n_date_format.dart';

enum HeatmapMetric { progress, activity }

class HeatmapUiCopy {
  final AppLocale locale;
  const HeatmapUiCopy(this.locale);

  bool get _en => locale == AppLocale.en;
  String get today => _en ? 'Today' : '今天';
  String get future => _en ? 'Upcoming day' : '尚未到来';
  String get noEntry => _en ? 'No diary entry' : '无日记';
  String get noMood => _en ? 'Mood not set' : '未记录心情';
  String get openDiary => _en ? 'Open diary' : '查看日记';
  String get writeDiary => _en ? 'Write diary' : '写日记';
  String get moodTitle => _en ? 'Mood calendar' : '心情日历';
  String get habitGroups => _en ? 'Habit groups' : '习惯分组';
  String get activityTitle => _en ? 'Activity · last 52 weeks' : '近 52 周活动';
  String get activitySubtitle => _en
      ? 'Combined tasks, habits, focus, time logs & diary'
      : '汇总待办、习惯、专注、足迹与日记';
  String get activityHint => _en
      ? 'Darker cells mean higher activity (0–5).'
      : '颜色越深表示越活跃（0–5 级）';
  String get progressHint => _en
      ? 'Goal completion levels (0–5).'
      : '按目标完成度分级（0–5 级）';
  String get inspectHint => _en
      ? 'Select a day for details (arrow keys work).'
      : '点击查看详情（支持方向键切换）';
  String get moodHint => _en ? 'Each color represents a mood.' : '每种颜色代表一种心情。';
  String get emptyProgress => _en ? 'No check-ins in this period' : '此周期暂无打卡记录';
  String get emptyActivity =>
      _en ? 'No activity recorded in this period' : '此周期暂无活动记录';
  String get emptyMood => _en ? 'No diary entries in this period' : '此周期暂无日记记录';
  String get low => _en ? 'Low' : '低';
  String get high => _en ? 'High' : '高';
  String metricTitle(HeatmapMetric metric) => metric == HeatmapMetric.activity
      ? (_en ? 'Activity calendar' : '活动日历')
      : (_en ? 'Habit progress calendar' : '习惯进度日历');
  String levelLabel(HeatmapMetric metric, int level) {
    final name = metric == HeatmapMetric.activity
        ? (_en ? 'Activity level' : '活跃等级')
        : (_en ? 'Progress level' : '达成等级');
    return '$name $level/5';
  }

  String activeDays(int days) =>
      _en ? '$days active ${days == 1 ? 'day' : 'days'}' : '$days 天活跃';
  String maximum(int level) => _en ? 'Peak level $level/5' : '最高 $level/5 级';
  String loggedDays(int days) =>
      _en ? '$days diary ${days == 1 ? 'day' : 'days'}' : '$days 天有日记';

  String mood(Mood value) => I18n.tr('diary.mood.${value.name}');

  String weekday(int day) => (_en
      ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
      : const ['一', '二', '三', '四', '五', '六', '日'])[day - 1];

  String month(DateTime date) => _en
      ? const [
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
        ][date.month - 1]
      : '${date.month}月';

  String range(DateTime start, DateTime end, {String? pattern}) =>
      '${I18nDateFormat.date(start, pattern: pattern, locale: locale)} – ${I18nDateFormat.date(end, pattern: pattern, locale: locale)}';
}
