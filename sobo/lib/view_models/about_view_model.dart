import 'package:flutter/foundation.dart';

import '../core/utils/safe_notify.dart';
import '../data/services/app_info_service.dart';

class AboutViewModel extends ChangeNotifier with SafeNotify {
  AboutViewModel(this._service);

  final AppInfoService _service;
  String _versionLabel = '확인 중...';

  String get versionLabel => _versionLabel;

  Future<void> load() async {
    String label;
    try {
      label = await _service.getVersionLabel();
    } catch (_) {
      label = '확인할 수 없음';
    }
    if (isDisposed) return;
    _versionLabel = label;
    notifyIfAlive();
  }
}
