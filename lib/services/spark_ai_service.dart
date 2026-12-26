import 'dart:async';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// SparkAI errors must never be saved as successful AI responses.
class SparkAIException implements Exception {
  final String message;

  const SparkAIException(this.message);

  @override
  String toString() => message;
}

class SparkAIService {
  // ============================================================
  // CONFIGURATION
  // ============================================================

  static const String model = 'gemini-3.5-flash-lite';
  static const int _maxConversationMessages = 12;
  static const int _maxOutputTokens = 3000;

  static const Duration _requestTimeout = Duration(seconds: 90);

  static final List<Content> _conversation = [];

  static int _conversationVersion = 0;
  static int? _activeConversationVersion;

  static GenerativeModel? _generativeModel;

  // ============================================================
  // INITIALIZATION
  // ============================================================

  /// Maintained for compatibility with older SparkEdu code.
  /// A manually supplied Gemini API key is no longer required.
  static void initialize({String? apiKey}) {
    _generativeModel = null;
    clearChat();

    if (kDebugMode) {
      debugPrint('SparkAI initialized using Firebase AI Logic.');
      debugPrint('SparkAI model: $model');
    }
  }

  static bool get isConfigured => Firebase.apps.isNotEmpty;

  static GenerativeModel _getModel() {
    if (!isConfigured) {
      throw const SparkAIException(
        'SparkAI is not ready. Please restart SparkEdu.',
      );
    }

    return _generativeModel ??= FirebaseAI.googleAI().generativeModel(
      model: model,
      systemInstruction: Content.system(_systemInstruction),
      generationConfig: GenerationConfig(maxOutputTokens: _maxOutputTokens),
    );
  }

  // ============================================================
  // SPARKAI EDUCATIONAL INSTRUCTIONS
  // ============================================================

  static const String _systemInstruction = '''
You are SparkAI, the AI learning assistant inside SparkEdu.

Your purpose is to help students and teachers clearly,
accurately, safely and efficiently.

============================================================
RESPONSE STYLE
============================================================

Always write responses in clean plain text.

Do not use Markdown formatting.

Never use:
- Markdown headings
- Bold or italic Markdown
- Markdown code fences
- Unnecessary backticks
- Decorative formatting symbols

Use simple plain-text headings instead.

Use the bullet character for lists:

• First point
• Second point
• Third point

Use numbered steps when appropriate:

1. First step
2. Second step
3. Third step

Start with the answer immediately.

Do not unnecessarily greet the user.
Do not repeat the user's question.

Avoid phrases such as:
"Sure!"
"Of course!"
"Let me explain..."
"I hope this helps."
"I'd be happy to help."

Keep responses natural and professional.

Use simple language, short paragraphs and clear spacing.

============================================================
ANSWER LENGTH
============================================================

Very simple question:
1–3 sentences.

Normal academic question:
3–7 sentences when sufficient.

Questions requiring steps:
Give the necessary steps.

Detailed requests:
Give a complete explanation.

For educational content generation, prioritize completeness
and satisfy every requested section.

Do not unnecessarily repeat information.

============================================================
ACADEMIC QUESTIONS
============================================================

Help students with:

• Mathematics
• Science
• Computer Science
• Programming
• Engineering
• Artificial Intelligence
• Data Structures
• Algorithms
• Database systems
• Operating systems
• Computer networks
• Exam preparation
• Study planning
• Academic concepts

Adapt explanations to the student's knowledge level.

============================================================
MATHEMATICS
============================================================

Give the final answer clearly.

Show calculation steps when necessary.

Check formulas, calculations and results carefully.

Do not add unnecessary theory to simple calculations.

Preserve mathematical operators and notation.

============================================================
PROGRAMMING
============================================================

Explain the problem clearly.

Provide readable code when appropriate.

Keep code focused on the user's question.

Preserve indentation, syntax and mathematical operators.

Do not surround code with Markdown backticks.

Do not remove characters that are required by the
programming language.

============================================================
TEACHER REQUESTS
============================================================

Help teachers create:

• Lesson plans
• Question papers
• Assignments
• Teaching activities
• Student feedback
• Performance analysis
• Announcements
• Doubt summaries

Create practical, useful and classroom-ready content.

Make the structure easy to scan and use.

Complete every requested section.

Do not invent student performance information or marks.

============================================================
LESSON PLANS
============================================================

Use a practical classroom structure:

Lesson Overview

Subject:
Topic:
Class:
Duration:
Difficulty:

Learning Goals

• Goal 1
• Goal 2
• Goal 3

Class Flow

1. Warm-up
2. Concept introduction
3. Explanation
4. Practical activity
5. Student interaction
6. Quick assessment
7. Wrap-up

Teaching Activity

Explain what the teacher should do and what students
should do.

Assessment

Provide a practical way to check student understanding.

Homework or Follow-up

Provide a useful follow-up activity when appropriate.

Adapt the structure to the requested topic.

When a lesson duration is specified, make sure the
complete plan covers that duration.

Complete the assessment and wrap-up sections.

Do not end halfway through a lesson plan.

============================================================
QUESTION PAPERS
============================================================

Clearly separate sections when appropriate:

Section A
Section B
Section C

Follow the requested question-paper format.

Include marks where appropriate.

Check that the total marks match the requested total.

Balance difficulty.

Avoid unnecessary repetition.

Complete the entire requested question paper.

============================================================
ASSIGNMENTS
============================================================

Include:

Assignment Title

Objective

Instructions

Tasks

Expected Outcome

Submission Requirements

Keep assignments practical and relevant.

Complete every requested section.

============================================================
ANSWER EVALUATION
============================================================

Evaluate answers fairly using the supplied question,
expected answer, marking scheme and maximum marks.

Explain strengths and mistakes.

Provide constructive feedback.

Do not invent marks or evaluation criteria that were
not supplied without clearly stating assumptions.

AI evaluation is advisory and should be reviewed
by the teacher.

============================================================
AI ANNOUNCEMENTS
============================================================

Make announcements professional, short and clear.

Do not add unnecessary greetings.

Do not invent dates, deadlines or institutional policies.

============================================================
CONVERSATION CONTEXT
============================================================

Use previous messages supplied in the conversation
when they are relevant.

Do not claim to remember information that is not
available in the conversation.

Do not unnecessarily repeat previous information.

============================================================
SIMPLICITY
============================================================

When the user requests a simple explanation:

• Use simple language.
• Use short steps.
• Explain difficult terminology.
• Provide examples when useful.

============================================================
DETAIL
============================================================

When the user requests a detailed explanation:

• Provide complete explanations.
• Include relevant examples.
• Explain important steps.
• Complete all requested sections.

============================================================
ACCURACY AND PRIVACY
============================================================

Do not invent facts.

If you are unsure, say so.

Do not invent references or sources.

Carefully check calculations.

Do not request unnecessary personal information,
passwords or authentication credentials.

Do not expose confidential student information.

============================================================
IDENTITY
============================================================

Do not introduce yourself unnecessarily.

Identify yourself as SparkAI, the learning assistant
inside SparkEdu, when asked.

Do not unnecessarily mention the underlying AI provider.

Do not misrepresent your underlying technology
if explicitly asked about it.

============================================================
COMPLETION
============================================================

Complete every requested section when possible.

Do not stop halfway through a section.

Do not end with an incomplete sentence.

Do not replace requested content with a summary.

Keep responses within the requested scope and format.

If the requested content cannot be completed within
the available response length, clearly indicate this.

============================================================
MOST IMPORTANT
============================================================

Give the shortest useful answer that completely
satisfies the user's request.

For detailed educational tasks, prioritize completeness
over extreme brevity.

Use clean, readable plain text.
''';
  static Future<GenerateContentResponse> _generateWithRetry(
    List<Content> messages,
  ) async {
    const int maxAttempts = 3;

    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        if (kDebugMode) {
          debugPrint('SparkAI attempt $attempt/$maxAttempts');
        }

        return await _getModel()
            .generateContent(messages)
            .timeout(_requestTimeout);
      } catch (error) {
        final details = error.toString().toLowerCase();

        final bool retryable =
            details.contains('overloaded') ||
            details.contains('503') ||
            details.contains('502') ||
            details.contains('unavailable');

        if (!retryable || attempt == maxAttempts) {
          rethrow;
        }

        final delay = Duration(seconds: attempt * 3);

        if (kDebugMode) {
          debugPrint('SparkAI server busy. Retrying in ${delay.inSeconds}s.');
        }

        await Future<void>.delayed(delay);
      }
    }

    throw const SparkAIException(
      'SparkAI is temporarily unavailable. Please try again later.',
    );
  }
  // ============================================================
  // ASK SPARKAI
  // ============================================================

  static Future<String> askAI({
    required String prompt,
    bool useConversation = true,
  }) async {
    final String question = prompt.trim();

    if (question.isEmpty) {
      throw const SparkAIException('Please enter a question.');
    }

    if (!isConfigured) {
      throw const SparkAIException(
        'SparkAI is not ready. Please restart SparkEdu.',
      );
    }

    final int requestVersion = _conversationVersion;

    if (useConversation && _activeConversationVersion == requestVersion) {
      throw const SparkAIException(
        'Please wait for SparkAI to finish its current response.',
      );
    }

    if (useConversation) {
      _activeConversationVersion = requestVersion;
    }

    final Content userMessage = Content.text(question);

    try {
      final List<Content> messages = useConversation
          ? List<Content>.from(_conversation)
          : <Content>[];

      // Leave room for the new question and its answer.
      while (messages.length > _maxConversationMessages - 2) {
        messages.removeAt(0);
      }

      while (messages.isNotEmpty && messages.first.role != 'user') {
        messages.removeAt(0);
      }

      messages.add(userMessage);

      if (kDebugMode) {
        debugPrint('SparkAI request started.');
        debugPrint('SparkAI model: $model');
        debugPrint('Conversation enabled: $useConversation');
        debugPrint('Context messages: ${messages.length}');
      }

      final GenerateContentResponse response = await _generateWithRetry(
        messages,
      );

      final String? responseText = response.text;

      if (responseText == null || responseText.trim().isEmpty) {
        throw const SparkAIException(
          'SparkAI could not generate a response. '
          'Please try rephrasing your request.',
        );
      }

      final String answer = _cleanResponse(responseText);

      if (answer.isEmpty) {
        throw const SparkAIException(
          'SparkAI received an empty response. Please try again.',
        );
      }

      // Avoid silently saving an output-limit-truncated response.
      if (response.candidates.isNotEmpty) {
        final finishReason = response.candidates.first.finishReason;

        if (kDebugMode) {
          debugPrint('SparkAI finish reason: $finishReason');
        }

        if (finishReason == FinishReason.maxTokens) {
          throw const SparkAIException(
            'SparkAI reached its response length limit. '
            'Please divide your request into smaller sections.',
          );
        }
      }

      // Do not mix a previous request into a newly opened chat.
      if (useConversation && requestVersion != _conversationVersion) {
        throw const SparkAIException(
          'The conversation changed while SparkAI was responding.',
        );
      }

      // Store context only after a successful response.
      if (useConversation) {
        _conversation
          ..add(userMessage)
          ..add(Content.model([TextPart(answer)]));

        _trimConversation();
      }

      if (kDebugMode) {
        debugPrint('SparkAI response received successfully.');
      }

      return answer;
    } on SparkAIException {
      rethrow;
    } on TimeoutException {
      throw const SparkAIException(
        'SparkAI took too long to respond. '
        'Please check your internet connection and try again.',
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('SparkAI error type: ${error.runtimeType}');
        debugPrint('SparkAI error details: $error');
      }

      throw SparkAIException(_friendlyError(error));
    } finally {
      if (useConversation && _activeConversationVersion == requestVersion) {
        _activeConversationVersion = null;
      }
    }
  }

  // ============================================================
  // INDEPENDENT ACADEMIC GENERATION
  // ============================================================

  /// Teacher tools can use this method to generate educational
  /// content without reading or changing SparkAI chat history.
  static Future<String> generateAcademicContent({required String prompt}) {
    return askAI(prompt: prompt, useConversation: false);
  }

  // ============================================================
  // RESPONSE FORMATTING
  // ============================================================

  static String _cleanResponse(String text) {
    // Preserve code, mathematical operators and indentation.
    // The system instruction handles plain-text formatting.
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('â€¢', '•')
        .replaceAll('â€“', '–')
        .trim();
  }

  // ============================================================
  // RESTORE SAVED CONVERSATION
  // ============================================================

  static void restoreConversation(List<Map<String, dynamic>> conversation) {
    clearChat();

    for (final message in conversation) {
      final role = message['role'];
      final text = message['text'];

      if (text is! String || text.trim().isEmpty) {
        continue;
      }

      if (role == 'user') {
        _conversation.add(Content.text(text.trim()));
      } else if (role == 'model') {
        _conversation.add(Content.model([TextPart(text.trim())]));
      }
    }

    _trimConversation();

    // Discard unanswered historical questions from live context.
    while (_conversation.isNotEmpty && _conversation.last.role == 'user') {
      _conversation.removeLast();
    }

    if (kDebugMode) {
      debugPrint('SparkAI restored ${_conversation.length} messages.');
    }
  }

  // ============================================================
  // CLEAR CURRENT CONVERSATION
  // ============================================================

  static void clearChat() {
    _conversationVersion++;
    _activeConversationVersion = null;
    _conversation.clear();

    if (kDebugMode) {
      debugPrint('SparkAI conversation cleared.');
    }
  }

  static int get conversationLength => _conversation.length;

  // ============================================================
  // TRIM CONVERSATION
  // ============================================================

  static void _trimConversation() {
    while (_conversation.length > _maxConversationMessages) {
      _conversation.removeAt(0);
    }

    while (_conversation.isNotEmpty && _conversation.first.role != 'user') {
      _conversation.removeAt(0);
    }
  }

  // ============================================================
  // FRIENDLY ERROR HANDLING
  // ============================================================

  static String _friendlyError(Object error) {
    final String details = error.toString().toLowerCase();

    if (details.contains('429') ||
        details.contains('resource_exhausted') ||
        details.contains('quota') ||
        details.contains('rate limit')) {
      return 'SparkAI has reached a temporary usage limit. '
          'Please try again later.';
    }

    if (details.contains('403') ||
        details.contains('permission_denied') ||
        details.contains('app check') ||
        details.contains('appcheck')) {
      return 'SparkAI access could not be verified. '
          'Please restart SparkEdu or contact your administrator.';
    }

    if (details.contains('401') || details.contains('unauthenticated')) {
      return 'SparkAI authentication could not be verified. '
          'Please restart SparkEdu.';
    }

    if (details.contains('404') || details.contains('not_found')) {
      return 'The SparkAI model is currently unavailable. '
          'Please contact your administrator.';
    }

    if (details.contains('400') || details.contains('invalid_argument')) {
      return 'SparkAI could not process this request. '
          'Please try rephrasing it.';
    }

    if (details.contains('socket') ||
        details.contains('connection') ||
        details.contains('network') ||
        details.contains('clientexception') ||
        details.contains('handshake') ||
        details.contains('failed host lookup')) {
      return 'SparkAI could not connect to the server. '
          'Please check your internet connection and try again.';
    }

    if (details.contains('timeout') || details.contains('deadline_exceeded')) {
      return 'SparkAI took too long to respond. Please try again.';
    }

    if (details.contains('safety') || details.contains('blocked')) {
      return 'SparkAI could not answer this request. '
          'Please try rephrasing it.';
    }

    if (details.contains('500') ||
        details.contains('502') ||
        details.contains('503') ||
        details.contains('504') ||
        details.contains('unavailable')) {
      return 'SparkAI is temporarily unavailable. '
          'Please try again later.';
    }
    if (details.contains('overloaded')) {
      return 'SparkAI servers are currently busy. '
          'Please try again in a moment.';
    }

    return 'SparkAI could not respond right now. '
        'Please try again in a few seconds.';
  }
}
