import 'package:material_ui/material_ui.dart';

import '../../../services/coding_ai_service.dart';
import '../../../services/spark_ai_service.dart';
import 'coding_theme.dart';
import 'coding_result_panel.dart';

abstract class CodingWorkspaceState<T extends StatefulWidget> extends State<T> {
  bool loading = false;
  String? error;
  Map<String, dynamic>? result;

  Color get accent;

  String value(String key) {
    return result?[key] as String? ?? '';
  }

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  bool checkSource(String source) {
    if (source.trim().isEmpty) {
      message('Please enter your source code.');
      return false;
    }

    if (source.length > 16000) {
      message('Please limit code to 16000 characters.');
      return false;
    }

    return true;
  }

  Future<void> request({
    required String feature,
    required String instructions,
    required Map<String, String> inputs,
    required Map<String, dynamic> schema,
    void Function(Map<String, dynamic>)? validate,
  }) async {
    if (loading) return;

    FocusScope.of(context).unfocus();

    setState(() {
      loading = true;
      error = null;
      result = null;
    });

    try {
      final response = await CodingAIService.generate(
        feature: feature,
        instructions: instructions,
        inputs: inputs,
        schema: schema,
      );

      validate?.call(response);

      if (!mounted) return;

      setState(() {
        result = response;
      });
    } on SparkAIException catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        error = 'Unable to process the request. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  Widget hero(String title, String description, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent, Color.lerp(accent, Colors.white, 0.18)!],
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
            description,
            style: const TextStyle(color: Colors.white, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget action(String title, IconData icon, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: Icon(icon),
        label: Text(loading ? 'SparkAI is analyzing...' : title),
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
        if (loading) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(color: accent),
        ],
        if (error != null) ...[
          const SizedBox(height: 14),
          Text(error!, style: const TextStyle(color: Colors.red, height: 1.5)),
        ],
      ],
    );
  }

  Widget choices(
    String title,
    List<String> options,
    String selected,
    ValueChanged<String> onChanged,
  ) {
    return Column(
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
              selected: option == selected,
              selectedColor: accent.withValues(alpha: 0.18),
              onSelected: loading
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
    );
  }

  Widget textPanel(String title, String text, IconData icon) {
    if (text.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return CodingResultPanel(
      title: title,
      icon: icon,
      accent: accent,
      child: SelectableText(
        text,
        style: const TextStyle(fontSize: 14, height: 1.6),
      ),
    );
  }

  Widget field(
    TextEditingController controller,
    String label,
    String hint, {
    int lines = 3,
  }) {
    return TextField(
      controller: controller,
      enabled: !loading,
      maxLines: lines,
      maxLength: 3000,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        alignLabelWithHint: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget workspace(String title, List<Widget> children) {
    return Scaffold(
      backgroundColor: CodingTheme.background,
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
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...children,
                  const SizedBox(height: 16),
                  const Text(
                    'Do not paste passwords, API keys, '
                    'access tokens or private information. '
                    'AI results should be independently verified.',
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
