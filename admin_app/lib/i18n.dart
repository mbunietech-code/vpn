import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Swahili (the default) or English, chosen on the sign-in or home screen.
final english = ValueNotifier<bool>(false);

const _store = FlutterSecureStorage();

String t(String sw, String en) => english.value ? en : sw;

Future<void> loadLanguage() async {
  try {
    english.value = await _store.read(key: 'lang') == 'en';
  } catch (_) {}
}

/// Shows the other language's name; a tap switches to it.
class LangButton extends StatelessWidget {
  const LangButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
        icon: const Icon(Icons.language, size: 18),
        label: Text(english.value ? 'Kiswahili' : 'English'),
        onPressed: () async {
          english.value = !english.value;
          try {
            await _store.write(key: 'lang', value: english.value ? 'en' : 'sw');
          } catch (_) {}
        },
      );
}
