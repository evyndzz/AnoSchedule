import 'package:get/get.dart';
import 'package:anoschedule/translation/en_us.dart';

class Translation extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
    'id_ID': EnUs().messages,
    // Fallback — agar tidak error jika locale lama en_US masih tersimpan di DB
    'en_US': EnUs().messages,
  };
}

