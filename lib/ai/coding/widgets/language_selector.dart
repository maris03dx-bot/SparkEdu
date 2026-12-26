import 'package:material_ui/material_ui.dart';

class LanguageSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String>? onChanged;
  final String label;
  final bool allowAuto;

  const LanguageSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Programming language',
    this.allowAuto = true,
  });

  static const languages = [
    'Auto Detect',
    'C',
    'C++',
    'C#',
    'Java',
    'Python',
    'Dart',
    'JavaScript',
    'TypeScript',
    'HTML',
    'CSS',
    'SQL',
    'PHP',
    'Kotlin',
    'Swift',
    'Go',
    'Rust',
    'R',
    'MATLAB',
    'Bash',
    'PowerShell',
    'Other',
  ];

  @override
  Widget build(BuildContext context) {
    final items = languages
        .where((item) => allowAuto || item != 'Auto Detect')
        .toList();

    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: items.contains(value) ? value : null,
          isExpanded: true,
          onChanged: onChanged == null
              ? null
              : (selected) {
                  if (selected != null) {
                    onChanged!(selected);
                  }
                },
          items: items.map((language) {
            return DropdownMenuItem<String>(
              value: language,
              child: Text(language),
            );
          }).toList(),
        ),
      ),
    );
  }
}
