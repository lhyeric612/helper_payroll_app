class HkHoliday {
  final DateTime date;
  final String nameZh;
  final String nameEn;

  const HkHoliday(this.date, this.nameZh, this.nameEn);
}

final List<HkHoliday> hkStatutoryHolidays = [
  // 2026 年 (15日)
  HkHoliday(DateTime(2026, 1, 1), '元旦', 'New Year\'s Day'),
  HkHoliday(DateTime(2026, 2, 17), '農曆年初一', 'Lunar New Year\'s Day'),
  HkHoliday(DateTime(2026, 2, 18), '農曆年初二', '2nd Day of Lunar New Year'),
  HkHoliday(DateTime(2026, 2, 19), '農曆年初三', '3rd Day of Lunar New Year'),
  HkHoliday(DateTime(2026, 4, 5), '清明節', 'Ching Ming Festival'),
  HkHoliday(DateTime(2026, 4, 6), '復活節星期一', 'Easter Monday'),
  HkHoliday(DateTime(2026, 5, 1), '勞動節', 'Labour Day'),
  HkHoliday(DateTime(2026, 5, 24), '佛誕', 'Birthday of the Buddha'),
  HkHoliday(DateTime(2026, 6, 19), '端午節', 'Tuen Ng Festival'),
  HkHoliday(DateTime(2026, 7, 1), '香港特別行政區成立紀念日', 'HKSAR Establishment Day'),
  HkHoliday(DateTime(2026, 9, 26), '中秋節翌日', 'Day following Mid-Autumn Festival'),
  HkHoliday(DateTime(2026, 10, 1), '國慶日', 'National Day'),
  HkHoliday(DateTime(2026, 10, 18), '重陽節', 'Chung Yeung Festival'),
  HkHoliday(DateTime(2026, 12, 21), '冬至', 'Winter Solstice'), // 或選 12月25日 聖誕節
  HkHoliday(DateTime(2026, 12, 25), '聖誕節', 'Christmas Day'),
];