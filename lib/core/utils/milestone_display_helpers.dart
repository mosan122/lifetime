const kSpanishMonths = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Formatea una fecha para mostrar en tarjetas y vistas de detalle de hito.
///
/// Ejemplo: `05 / 06 / 2024`
String formatEventDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')} / '
    '${date.month.toString().padLeft(2, '0')} / '
    '${date.year}';

/// Antetítulo del timeline: `12 julio`.
String formatTimelineDayMonth(DateTime date) =>
    '${date.day} ${kSpanishMonths[date.month - 1]}';

const kDatePrecisionDay = 'day';
const kDatePrecisionYear = 'year';

/// Cualquier valor distinto de `year` se trata como día, incluidos datos antiguos.
String normalizeDatePrecision(String? raw) =>
    raw?.trim().toLowerCase() == kDatePrecisionYear
        ? kDatePrecisionYear
        : kDatePrecisionDay;

bool isYearPrecision(String? raw) =>
    normalizeDatePrecision(raw) == kDatePrecisionYear;

/// Una fecha de solo año se guarda el 1 de enero de ese año.
DateTime dateForPrecision(DateTime date, String? precision) =>
    isYearPrecision(precision) ? DateTime(date.year, 1, 1) : date;

/// `Hacia 2012` cuando solo se conoce el año.
String formatApproximateYear(DateTime date) => 'Hacia ${date.year}';

String formatTimelineKickerDate(DateTime date, String? precision) =>
    isYearPrecision(precision)
        ? formatApproximateYear(date)
        : formatTimelineDayMonth(date);

String formatMilestoneDateLabel(DateTime date, String? precision) =>
    isYearPrecision(precision)
        ? formatApproximateYear(date)
        : formatEventDate(date);
