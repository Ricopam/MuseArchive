import 'package:flutter/material.dart';

import '../../services/setlist_fm_service.dart';
import '../../utils/design_system.dart';
import '../../widgets/common_widgets.dart';

/// 설정의 setlist.fm API 키 입력(Discogs 토큰과 같은 방식으로 기기에만 저장)
class SetlistFmSettingsCard extends StatefulWidget {
  const SetlistFmSettingsCard({super.key});

  @override
  State<SetlistFmSettingsCard> createState() => _SetlistFmSettingsCardState();
}

class _SetlistFmSettingsCardState extends State<SetlistFmSettingsCard> {
  final _key = TextEditingController();

  @override
  void initState() {
    super.initState();
    SetlistFmService.readApiKey().then((value) {
      if (mounted && value != null) _key.text = value;
    });
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await SetlistFmService.saveApiKey(_key.text);
      if (mounted) SuccessSnackBar.show(context, 'setlist.fm 키를 저장했어요');
    } catch (e) {
      debugPrint('setlist.fm 키 저장 실패: $e');
      if (mounted) ErrorSnackBar.show(context, '키를 저장하지 못했어요. 다시 시도해 주세요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        Text('setlist.fm API', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          '공연 셋리스트를 불러와요. 비상업 용도로 무료이며 키는 이 기기에만 저장돼요.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.tokens.text2,
          ),
        ),
        const SizedBox(height: 16),
        Material(
          color: context.tokens.surface,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('setlistfm-key'),
                  controller: _key,
                  decoration: const InputDecoration(
                    labelText: 'setlist.fm API Key',
                    hintText: 'setlist.fm 설정 > API에서 발급한 키',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: _save, child: const Text('저장')),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
