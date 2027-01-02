import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';
import 'package:guess_it/utils/icon_mapping.dart';
import 'package:guess_it/utils/word_filter.dart';

/// Words the AI came up with, and the icon it picked for the deck.
class AiDeckResult {
  final List<String> words;
  final String? iconKey;
  const AiDeckResult(this.words, this.iconKey);
}

/// Thrown with a message that can be shown to the player as is.
class AiGenerationException implements Exception {
  final String message;
  const AiGenerationException(this.message);
  @override
  String toString() => message;
}

/// Makes deck words with Gemini through Firebase AI Logic (Gemini Developer
/// API, free tier). Needs Firebase AI Logic turned on for the project.
class AiWordGenerator {
  static const model = 'gemini-3.5-flash-lite';

  /// The instructions sent to the AI. Also shown to players who would
  /// rather paste it into a chatbot of their own.
  static String buildPrompt({
    required String topic,
    String details = '',
    int count = 60,
    List<String> avoid = const [],
  }) {
    final buffer = StringBuffer()
      ..writeln('Make a list of $count words or short phrases for a party '
          'guessing game. One player holds the phone to their forehead and '
          'can\'t see the word; their friends give clues until they guess it.')
      ..writeln()
      ..writeln('Topic: $topic');
    if (details.trim().isNotEmpty) {
      buffer.writeln('Details: ${details.trim()}');
    }
    buffer
      ..writeln()
      ..writeln('Rules:')
      ..writeln('- Be specific to the topic: names of characters, people, '
          'places, objects, events and famous lines that belong to this '
          'topic. Skip generic words that could fit any topic (like '
          '"adventure", "courage", "magic", "battle").')
      ..writeln('- Pick concrete things that friends can describe or act out, '
          'not abstract ideas or textbook terms.')
      ..writeln('- Famous lines must be short exact quotes people recognize '
          '(like "Jesus wept" or "You shall not pass!"), never a paraphrase '
          'or a general saying.')
      ..writeln('- Don\'t include words about the topic itself (like '
          '"sequel", "series", "symbolism", "fans").')
      ..writeln('- Use the full name people know ("Cair Paravel", not "Cair" '
          'and "Paravel" separately). Each item is 1 to 5 words.')
      ..writeln('- Mostly things a casual fan would know, plus some harder '
          'ones for big fans.')
      ..writeln('- Family friendly.')
      ..writeln('- No duplicates, no numbering, no notes in brackets, no '
          'explanations.');
    if (avoid.isNotEmpty) {
      buffer.writeln('- Don\'t repeat any of these: ${avoid.join(', ')}');
    }
    return buffer.toString();
  }

  /// Asks the AI for words. Throws [AiGenerationException] on failure.
  Future<AiDeckResult> generate({
    required String topic,
    String details = '',
    int count = 60,
    List<String> avoid = const [],
  }) async {
    final schema = Schema.object(properties: {
      'words': Schema.array(items: Schema.string()),
      // A plain string: the icon list is too long for an enum (the API
      // rejects big enums), so the choices go in the prompt instead.
      'icon': Schema.string(
        description: 'One icon name from the list in the prompt.',
      ),
    });

    final gemini = FirebaseAI.googleAI().generativeModel(
      model: model,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: schema,
        temperature: 0.9,
      ),
    );

    final prompt = '${buildPrompt(
      topic: topic,
      details: details,
      count: count,
      avoid: avoid,
    )}\nAlso pick the icon whose picture best matches what the topic is '
        'about (for example "dinosaurs" for a dinosaur deck, "space" for '
        'planets). Choose by the subject itself, not a movie or show related '
        'to it, unless the deck is about that movie or show. Use one of these '
        'icon names exactly, or "category" if none fits: '
        '${IconMapping.keys.join(', ')}.';

    try {
      final response = await gemini
          .generateContent([Content.text(prompt)]).timeout(
              const Duration(seconds: 60));
      final text = response.text;
      if (text == null || text.isEmpty) {
        throw const AiGenerationException(
            'The AI didn\'t come up with anything. Try a different topic.');
      }
      final json = jsonDecode(text) as Map<String, dynamic>;
      final words = cleanWords(
        (json['words'] as List<dynamic>? ?? []).whereType<String>(),
        avoid: avoid,
      );
      if (words.isEmpty) {
        throw const AiGenerationException(
            'The AI didn\'t come up with usable words. Try a different topic.');
      }
      final icon = (json['icon'] as String?)?.trim().toLowerCase().replaceAll(' ', '_');
      return AiDeckResult(
          words, icon != null && IconMapping.isKnownKey(icon) ? icon : null);
    } on AiGenerationException {
      rethrow;
    } on QuotaExceeded {
      throw const AiGenerationException(
          'The free AI is busy right now. Try again in a minute, or use '
          '"Use another AI" below.');
    } on ServiceApiNotEnabled {
      throw const AiGenerationException(
          'The AI isn\'t switched on yet. Use "Use another AI" below for now.');
    } on UnsupportedUserLocation {
      throw const AiGenerationException(
          'The AI isn\'t available in your country. Use "Use another AI" '
          'below instead.');
    } on FirebaseAIException catch (e) {
      debugPrint('AiWordGenerator.generate server error: $e');
      throw const AiGenerationException(
          'The AI couldn\'t make this deck right now. Try again, or use '
          '"Use another AI" below.');
    } catch (e) {
      debugPrint('AiWordGenerator.generate error: $e');
      throw const AiGenerationException(
          'Couldn\'t reach the AI. Check your internet connection, or use '
          '"Use another AI" below.');
    }
  }

  /// Trims, drops duplicates (ignoring case), very short or long entries,
  /// anything in [avoid] and anything the word filter flags.
  static List<String> cleanWords(Iterable<String> raw,
      {List<String> avoid = const []}) {
    final seen = {for (final w in avoid) w.toLowerCase()};
    final result = <String>[];
    for (var word in raw) {
      // Drop list markers ("1. ", "- ") but keep titles like "1984".
      word = word.trim().replaceFirst(RegExp(r'^(\d+[\.\)]\s+|[\-\*•]\s*)'), '');
      word = word.trim();
      if (word.length < 2 || word.length > 40) continue;
      if (WordFilter.isInappropriate(word)) continue;
      if (seen.add(word.toLowerCase())) result.add(word);
    }
    return result;
  }
}
