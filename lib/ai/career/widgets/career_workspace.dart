import 'package:material_ui/material_ui.dart';

import '../../../services/career_ai_service.dart';
import '../../../services/spark_ai_service.dart';

class CareerTheme {
  static const purple = Color(0xFF6B4FD3);
  static const background = Color(0xFFF7F5FA);
  static const blue = Color(0xFF2476D2);
  static const teal = Color(0xFF168E99);
  static const orange = Color(0xFFB86B18);
  static const green = Color(0xFF15966B);
}

abstract class CareerWorkspaceState<T extends StatefulWidget> extends State<T> {
  bool busy = false;
  String? error;

  Color get accent;

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  bool requireText(String text, String label) {
    if (text.trim().isEmpty) {
      message('Please enter $label.');
      return false;
    }

    return true;
  }

  Future<void> request({
    required String feature,
    required String instructions,
    required Map<String, String> inputs,
    required Map<String, dynamic> schema,
    required void Function(Map<String, dynamic>) onSuccess,
    void Function(Map<String, dynamic>)? validate,
  }) async {
    if (busy) return;

    FocusScope.of(context).unfocus();

    setState(() {
      busy = true;
      error = null;
    });

    try {
      final data = await CareerAIService.generate(
        feature: feature,
        instructions: instructions,
        inputs: inputs,
        schema: schema,
      );

      validate?.call(data);

      if (!mounted) return;

      setState(() {
        onSuccess(data);
      });
    } on SparkAIException catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        error = 'Unable to prepare career guidance.';
      });
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Widget panel(String title, IconData icon, Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: accent,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 26),
          child,
        ],
      ),
    );
  }

  Widget section(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SelectableText(content, style: const TextStyle(height: 1.5)),
        ],
      ),
    );
  }

  Widget field(
    TextEditingController controller,
    String label,
    String hint, {
    int lines = 2,
    int limit = 1500,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        enabled: !busy,
        maxLines: lines,
        maxLength: limit,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: lines > 1,
          filled: true,
          fillColor: CareerTheme.background,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget choices(
    String title,
    List<String> options,
    String selected,
    ValueChanged<String> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map((option) {
              return ChoiceChip(
                label: Text(option),
                selected: selected == option,
                selectedColor: accent.withValues(alpha: 0.16),
                onSelected: busy
                    ? null
                    : (_) {
                        setState(() {
                          onChanged(option);
                        });
                      },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget action(String label, IconData icon, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: busy ? null : onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.all(16),
        ),
      ),
    );
  }

  Widget status() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (busy) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(color: accent),
          const SizedBox(height: 8),
          const Text('SparkAI is preparing your guidance...'),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: const TextStyle(color: Colors.red, height: 1.5)),
        ],
      ],
    );
  }

  Widget page(
    String title,
    String subtitle,
    IconData icon,
    List<Widget> children,
  ) {
    return Scaffold(
      backgroundColor: CareerTheme.background,
      appBar: AppBar(
        title: Text(title),
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          accent,
                          Color.lerp(accent, Colors.white, 0.18)!,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: Colors.white, size: 42),
                        const SizedBox(height: 14),
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Colors.white,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Use general academic details only. '
                    'Do not enter personal identifiers, '
                    'contact details or credentials.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ...children,
                  status(),
                  const SizedBox(height: 18),
                  const Text(
                    'Career guidance is educational and '
                    'does not guarantee employment. '
                    'Verify requirements with official sources.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
