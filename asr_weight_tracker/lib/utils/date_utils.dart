import 'package:intl/intl.dart';

String todayYmd() => DateFormat('yyyy-MM-dd').format(DateTime.now());

String ymd(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);
