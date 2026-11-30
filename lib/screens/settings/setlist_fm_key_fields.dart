import 'package:flutter/material.dart';

import '../../services/setlist_fm_service.dart';

/// 설정 'setlist.fm' 시트의 API 키 입력·저장(Discogs 토큰과 같은 방식으로 기기에만 저장)
class SetlistFmKeyFields extends StatefulWidget {
  const SetlistFmKeyFields({super.key, this.onSaved, this.onError});

  /// 저장 뒤 설정 화면이 '설정됨' 표시를 고치고 시트를 닫도록 저장한 키를 알린다
  final ValueChanged<String>? onSaved;

  /// 저장 실패 문구(시트 결과 줄에 보인다)
  final ValueChanged<String>? onError;

  @override
  State<SetlistFmKeyFields> createState() => _SetlistFmKeyFieldsState();
}

class _SetlistFmKeyFieldsState extends State<SetlistFmKeyFields> {
  final _key = TextEditingController();
  bool _saving = false;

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
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await SetlistFmService.saveApiKey(_key.text);
      widget.onSaved?.call(_key.text.trim());
    } catch (e) {
      debugPrint('setlist.fm 키 저장 실패: $e');
      widget.onError?.call('키를 저장하지 못했어요. 다시 시도해 주세요');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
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
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('저장'),
        ),
      ],
    );
  }
}
