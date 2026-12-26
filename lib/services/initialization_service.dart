import 'package:flutter/foundation.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:guess_it/utils/error_reporter.dart';

/// Gets decks onto the device. Runs in the background after the app is shown.
class InitializationService {
  /// True while the first-run download or a background sync is in progress.
  static final ValueNotifier<bool> isSyncing = ValueNotifier(false);

  final CategoryRepository _categoryRepository;

  InitializationService([CategoryRepository? repository])
      : _categoryRepository = repository ?? CategoryRepository();

  Future<void> initialize() async {
    if (isSyncing.value) return;
    isSyncing.value = true;
    try {
      if (!await _categoryRepository.hasInitialData()) {
        // Nothing on the device yet: download decks, or fall back to the
        // built-in starter decks when offline.
        final synced = await _categoryRepository.syncData();
        if (!synced || !await _categoryRepository.hasInitialData()) {
          await _categoryRepository.loadInitialData();
        }
      } else if (await _categoryRepository.shouldSyncData()) {
        await _categoryRepository.syncData();
      }
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'InitializationService.initialize');
      try {
        if (!await _categoryRepository.hasInitialData()) {
          await _categoryRepository.loadInitialData();
        }
      } catch (e) {
        debugPrint('InitializationService fallback error: $e');
      }
    } finally {
      isSyncing.value = false;
    }
  }
}
