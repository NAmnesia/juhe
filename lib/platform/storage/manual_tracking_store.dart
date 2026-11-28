/// 独立「单号查件」本地持久化（独立 Hive Box，与电商自动同步包裹列表完全隔离）
library;

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../core/models/manual_tracking.dart';
import '../../core/models/package_status.dart';

const String kManualTrackingsBox = 'manual_trackings';

class ManualTrackingStore {
  static const String _boxName = kManualTrackingsBox;
  Box? _box;

  static Future<void> initialize() async {
    if (!Hive.isBoxOpen(_boxName)) {
      try {
        await Hive.openBox(_boxName);
      } catch (e) {
        debugPrint('[ManualTrackingStore] openBox failed: $e');
      }
    }
  }

  Box? get _safeBox {
    if (_box != null && _box!.isOpen) return _box;
    try {
      if (Hive.isBoxOpen(_boxName)) {
        _box = Hive.box(_boxName);
        return _box;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _ensureInit() async {
    if (_safeBox != null) return;
    try {
      _box = Hive.isBoxOpen(_boxName)
          ? Hive.box(_boxName)
          : await Hive.openBox(_boxName);
    } catch (_) {}
  }

  List<ManualTrackingItem> readAll() {
    final box = _safeBox;
    if (box == null) return const [];
    final items = <ManualTrackingItem>[];
    for (final raw in box.values) {
      if (raw is Map) {
        try {
          final item = ManualTrackingItem.fromJson(raw);
          if (item.id.isNotEmpty && item.trackingNumber.isNotEmpty) {
            items.add(item);
          }
        } catch (e) {
          debugPrint('[ManualTrackingStore] decode item failed: $e');
        }
      }
    }
    items.sort((a, b) {
      // 未取件在前，已取件在后；同类按加入时间倒序
      if (a.isCompleted != b.isCompleted) {
        return a.isCompleted ? 1 : -1;
      }
      if (a.status.isArrived != b.status.isArrived) {
        return a.status.isArrived ? -1 : 1;
      }
      return b.addedAt.compareTo(a.addedAt);
    });
    return items;
  }

  Future<void> put(ManualTrackingItem item) async {
    await _ensureInit();
    await _safeBox?.put(item.id, item.toJson());
  }

  Future<void> delete(String id) async {
    await _ensureInit();
    await _safeBox?.delete(id);
  }

  Future<void> clear() async {
    await _ensureInit();
    await _safeBox?.clear();
  }
}
