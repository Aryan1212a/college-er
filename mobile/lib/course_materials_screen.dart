import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:share_plus/share_plus.dart';

import 'services/api_client.dart';
import 'theme/app_theme.dart';

class CourseMaterialsScreen extends StatefulWidget {
  const CourseMaterialsScreen({
    super.key,
    required this.api,
    required this.offeringId,
    required this.courseName,
    this.canUpload = false,
  });

  final ApiClient api;
  final int offeringId;
  final String courseName;
  final bool canUpload;

  @override
  State<CourseMaterialsScreen> createState() => _CourseMaterialsScreenState();
}

class _CourseMaterialsScreenState extends State<CourseMaterialsScreen> {
  List _materials = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows =
          await widget.api.get(
                '/api/v1/offerings/${widget.offeringId}/materials',
              )
              as List;
      if (mounted) setState(() => _materials = rows);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final title = TextEditingController(
      text: file.name.replaceFirst(RegExp(r'\.[^.]+$'), ''),
    );
    final description = TextEditingController();
    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add course material'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title'),
              maxLength: 200,
            ),
            TextFormField(
              controller: description,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLength: 5000,
              maxLines: 3,
            ),
            const SizedBox(height: 8),
            Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (title.text.trim().length >= 2) {
                Navigator.pop(context, {
                  'title': title.text.trim(),
                  'description': description.text.trim(),
                });
              }
            },
            child: const Text('Upload'),
          ),
        ],
      ),
    );
    title.dispose();
    description.dispose();
    if (details == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.uploadFile(
        '/api/v1/offerings/${widget.offeringId}/materials',
        filename: file.name,
        bytes: bytes,
        fields: {
          'title': details['title']!,
          if (details['description']!.isNotEmpty)
            'description': details['description']!,
        },
      );
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(Map<String, dynamic> material) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await widget.api.getBytes(
        '/api/v1/materials/${material['id']}/download',
      );
      await SharePlus.instance.share(
        ShareParams(
          title: material['title']?.toString() ?? 'Course material',
          files: [
            XFile.fromData(
              bytes,
              mimeType: material['content_type']?.toString(),
            ),
          ],
          fileNameOverrides: [material['filename']?.toString() ?? 'material'],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Learning materials')),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.courseName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (widget.canUpload)
            FilledButton.icon(
              onPressed: _busy ? null : _upload,
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('Upload material'),
            ),
          if (!_loading) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _openTutor(),
              icon: const Icon(Icons.forum_outlined),
              label: const Text('Ask the course tutor'),
            ),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_materials.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No course materials have been uploaded. The tutor can search online when it cannot find a course answer.',
              ),
            )
          else
            ..._materials.map((row) {
              final material = Map<String, dynamic>.from(row);
              final size = ((material['size_bytes'] as num) / 1024).ceil();
              return Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(material['title']?.toString() ?? 'Material'),
                      subtitle: Text(
                        '${material['filename']} · $size KB'
                        '${material['description'] == null ? '' : '\n${material['description']}'}',
                      ),
                      isThreeLine: material['description'] != null,
                      trailing: IconButton(
                        tooltip: 'Download material',
                        onPressed: _busy ? null : () => _download(material),
                        icon: const Icon(Icons.download_outlined),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _busy ? null : () => _openTools(material),
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: const Text('AI study tools'),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    ),
  );

  Future<void> _openTools(Map<String, dynamic> material) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MaterialLearningToolsScreen(
          api: widget.api,
          material: material,
          courseName: widget.courseName,
        ),
      ),
    );
  }

  Future<void> _openTutor() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CourseTutorScreen(
          api: widget.api,
          offeringId: widget.offeringId,
          courseName: widget.courseName,
        ),
      ),
    );
  }
}

class CourseTutorScreen extends StatefulWidget {
  const CourseTutorScreen({
    super.key,
    required this.api,
    required this.offeringId,
    required this.courseName,
  });

  final ApiClient api;
  final int offeringId;
  final String courseName;

  @override
  State<CourseTutorScreen> createState() => _CourseTutorScreenState();
}

class _CourseTutorScreenState extends State<CourseTutorScreen> {
  static const _storage = FlutterSecureStorage();
  final _question = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  bool _sending = false;
  String? _error;
  String? _lastQuestion;
  bool _historyLoaded = false;

  String get _historyKey => 'tutor_history_${widget.offeringId}';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final saved = await _storage.read(key: _historyKey);
      if (saved != null && widget.api.token != null) {
        final record = jsonDecode(saved) as Map<String, dynamic>;
        if (record['token'] == widget.api.token && mounted) {
          _messages.addAll(
            (record['messages'] as List).map(
              (item) => Map<String, dynamic>.from(item),
            ),
          );
        } else {
          await _storage.delete(key: _historyKey);
        }
      }
    } catch (_) {
      // Keep the tutor usable when local history is unavailable or corrupt.
    } finally {
      if (mounted) setState(() => _historyLoaded = true);
    }
  }

  Future<void> _saveHistory() async {
    final token = widget.api.token;
    if (token == null) return;
    try {
      await _storage.write(
        key: _historyKey,
        value: jsonEncode({
          'token': token,
          'messages': _messages.length > 100
              ? _messages.sublist(_messages.length - 100)
              : _messages,
        }),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save this conversation on your device.',
        );
      }
    }
  }

  @override
  void dispose() {
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send({String? retry}) async {
    final question = (retry ?? _question.text).trim();
    if (_sending || question.length < 2) return;
    final previousMessages =
        retry != null && _messages.isNotEmpty && _messages.last['user'] == true
        ? _messages.take(_messages.length - 1)
        : _messages;
    final history = previousMessages
        .map(
          (message) => {
            'role': message['user'] == true ? 'user' : 'assistant',
            'content': (message['text'] ?? message['answer'] ?? '').toString(),
          },
        )
        .where((turn) => (turn['content'] as String).isNotEmpty)
        .toList()
        .reversed
        .take(8)
        .toList()
        .reversed
        .toList();
    if (retry == null) _question.clear();
    setState(() {
      _sending = true;
      _error = null;
      _lastQuestion = question;
      if (retry == null) _messages.add({'user': true, 'text': question});
    });
    await _saveHistory();
    try {
      final result = await widget.api.post(
        '/api/v1/offerings/${widget.offeringId}/tutor',
        {'question': question, 'history': history},
      );
      if (mounted) {
        setState(() => _messages.add(Map<String, dynamic>.from(result)));
        await _saveHistory();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              _scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Course tutor'),
      actions: [
        IconButton(
          tooltip: 'Clear saved conversation',
          onPressed: _sending || _messages.isEmpty
              ? null
              : () async {
                  setState(() {
                    _messages.clear();
                    _error = null;
                  });
                  try {
                    await _storage.delete(key: _historyKey);
                  } catch (_) {}
                },
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppColors.primaryLight),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.courseName} · course materials first, web sources if needed',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: !_historyLoaded
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome,
                          size: 42,
                          color: AppColors.primaryLight,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'What are you studying?',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Ask questions grounded in ${widget.courseName} materials. Tap a prompt to get started. Your conversation is saved securely on this device.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        for (final prompt in [
                          'Summarize the key ideas',
                          'Explain a difficult concept',
                          'Make a study plan',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ActionChip(
                              avatar: const Icon(Icons.arrow_upward, size: 16),
                              label: Text(prompt),
                              onPressed: _sending
                                  ? null
                                  : () {
                                      _question.text = prompt;
                                      _send();
                                    },
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length + (_sending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (_sending && index == _messages.length) {
                      return const Align(
                        alignment: Alignment.centerLeft,
                        child: Card(
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text('Searching course materials…'),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    final message = _messages[index];
                    final isUser = message['user'] == true;
                    return Align(
                      alignment: isUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .86,
                        ),
                        child: Card(
                          color: isUser
                              ? AppColors.primary.withValues(alpha: .22)
                              : AppColors.surface,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  message['text']?.toString() ??
                                      message['answer']?.toString() ??
                                      '',
                                ),
                                if (!isUser)
                                  for (final item
                                      in (message['sources'] as List? ??
                                          const []))
                                    Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        childrenPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          item['type'] == 'web'
                                              ? Icons.public
                                              : Icons.menu_book_outlined,
                                        ),
                                        title: Text(
                                          item['type'] == 'web'
                                              ? 'Web · ${item['title'] ?? 'Source'}'
                                              : item['title']?.toString() ??
                                                    'Course source',
                                        ),
                                        subtitle: Text(
                                          item['type'] == 'web'
                                              ? 'Online source · URL below'
                                              : 'Course material · ${item['filename']} · chunk ${item['chunk']}',
                                        ),
                                        children: [
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 8,
                                              ),
                                              child: SelectableText(
                                                item['excerpt']?.toString() ??
                                                    '',
                                              ),
                                            ),
                                          ),
                                          if (item['type'] == 'web')
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 8,
                                                ),
                                                child: SelectableText(
                                                  item['url']?.toString() ?? '',
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
                TextButton.icon(
                  onPressed: _sending || _lastQuestion == null
                      ? null
                      : () => _send(retry: _lastQuestion),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _question,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1500,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Ask about your course…',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  tooltip: 'Send question',
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class MaterialLearningToolsScreen extends StatefulWidget {
  const MaterialLearningToolsScreen({
    super.key,
    required this.api,
    required this.material,
    required this.courseName,
  });

  final ApiClient api;
  final Map<String, dynamic> material;
  final String courseName;

  @override
  State<MaterialLearningToolsScreen> createState() =>
      _MaterialLearningToolsScreenState();
}

class _MaterialLearningToolsScreenState
    extends State<MaterialLearningToolsScreen> {
  String _tool = 'summary';
  Map<String, dynamic>? _result;
  bool _loading = false;
  String? _error;
  int _quizIndex = 0;
  List<int?> _quizAnswers = [];
  List<bool> _quizChecked = [];
  bool _quizFinished = false;
  int _flashcardIndex = 0;
  bool _showFlashcardAnswer = false;

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await widget.api.post(
        '/api/v1/materials/${widget.material['id']}/learning-tools',
        {'tool': _tool},
      );
      if (mounted) {
        setState(() {
          _result = Map<String, dynamic>.from(result);
          if (_tool == 'quiz') {
            final count = (_result!['questions'] as List).length;
            _quizAnswers = List<int?>.filled(count, null);
            _quizChecked = List<bool>.filled(count, false);
            _quizIndex = 0;
            _quizFinished = false;
          }
          if (_tool == 'flashcards') {
            _flashcardIndex = 0;
            _showFlashcardAnswer = false;
          }
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectTool(String tool) {
    setState(() {
      _tool = tool;
      _result = null;
      _error = null;
    });
  }

  Widget _resultView() {
    final result = _result;
    if (result == null) return const SizedBox.shrink();
    if (_tool == 'summary') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _ResultIcon(
                icon: Icons.auto_awesome,
                label: 'QUICK SUMMARY',
              ),
              const Spacer(),
              Text(
                '${(result['key_points'] as List).length} key points',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            result['summary']?.toString() ?? '',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 22),
          Text(
            'Remember these',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < (result['key_points'] as List).length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: .2),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        color: AppColors.primaryLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text((result['key_points'] as List)[i].toString()),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    if (_tool == 'quiz') {
      return _quizView(result['questions'] as List);
    }
    return _flashcardsView(result['cards'] as List);
  }

  Widget _quizView(List questions) {
    if (_quizFinished) {
      var score = 0;
      for (var i = 0; i < questions.length; i++) {
        final question = Map<String, dynamic>.from(questions[i]);
        if (_quizAnswers[i] == question['correct_option']) score++;
      }
      return Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: .15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.emoji_events_outlined,
              color: AppColors.teal,
              size: 38,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Practice complete',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            '$score of ${questions.length} correct',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(color: AppColors.primaryLight),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _quizAnswers = List<int?>.filled(questions.length, null);
              _quizChecked = List<bool>.filled(questions.length, false);
              _quizIndex = 0;
              _quizFinished = false;
            }),
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      );
    }

    final question = Map<String, dynamic>.from(questions[_quizIndex]);
    final options = question['options'] as List;
    final correct = question['correct_option'] as int;
    final checked = _quizChecked[_quizIndex];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const _ResultIcon(
              icon: Icons.quiz_outlined,
              label: 'KNOWLEDGE CHECK',
            ),
            const Spacer(),
            Text(
              '${_quizIndex + 1} / ${questions.length}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: (_quizIndex + 1) / questions.length,
            minHeight: 5,
            backgroundColor: AppColors.outline,
            color: AppColors.teal,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          question['question'].toString(),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < options.length; i++)
          _QuizOption(
            label: String.fromCharCode(65 + i),
            text: options[i].toString(),
            selected: _quizAnswers[_quizIndex] == i,
            correct: checked && i == correct,
            incorrect: checked && _quizAnswers[_quizIndex] == i && i != correct,
            enabled: !checked,
            onTap: () => setState(() => _quizAnswers[_quizIndex] = i),
          ),
        if (checked) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color:
                  (_quizAnswers[_quizIndex] == correct
                          ? AppColors.teal
                          : AppColors.warning)
                      .withValues(alpha: .12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _quizAnswers[_quizIndex] == correct
                      ? 'That’s right!'
                      : 'Review this one',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(question['explanation'].toString()),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _quizAnswers[_quizIndex] == null
                ? null
                : () => setState(() {
                    if (!checked) {
                      _quizChecked[_quizIndex] = true;
                    } else if (_quizIndex == questions.length - 1) {
                      _quizFinished = true;
                    } else {
                      _quizIndex++;
                    }
                  }),
            icon: Icon(
              checked && _quizIndex == questions.length - 1
                  ? Icons.flag_outlined
                  : checked
                  ? Icons.arrow_forward
                  : Icons.check,
            ),
            label: Text(
              checked
                  ? _quizIndex == questions.length - 1
                        ? 'See my score'
                        : 'Next question'
                  : 'Check answer',
            ),
          ),
        ),
      ],
    );
  }

  Widget _flashcardsView(List cards) {
    final card = Map<String, dynamic>.from(cards[_flashcardIndex]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const _ResultIcon(icon: Icons.style_outlined, label: 'FLASHCARDS'),
            const Spacer(),
            Text(
              '${_flashcardIndex + 1} / ${cards.length}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: (_flashcardIndex + 1) / cards.length,
            minHeight: 5,
            backgroundColor: AppColors.outline,
            color: AppColors.primaryLight,
          ),
        ),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: () =>
              setState(() => _showFlashcardAnswer = !_showFlashcardAnswer),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: animation, child: child),
            ),
            child: Container(
              key: ValueKey('$_flashcardIndex-$_showFlashcardAnswer'),
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 230),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  colors: _showFlashcardAnswer
                      ? const [Color(0xFF075B56), Color(0xFF183B49)]
                      : const [Color(0xFF243B68), Color(0xFF17243B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: Colors.white.withValues(alpha: .12)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _showFlashcardAnswer
                        ? Icons.lightbulb_outline
                        : Icons.touch_app_outlined,
                    color: Colors.white70,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _showFlashcardAnswer ? 'ANSWER' : 'QUESTION',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.4,
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    (_showFlashcardAnswer ? card['back'] : card['front'])
                        .toString(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton.icon(
            onPressed: () =>
                setState(() => _showFlashcardAnswer = !_showFlashcardAnswer),
            icon: Icon(
              _showFlashcardAnswer
                  ? Icons.flip_to_front_outlined
                  : Icons.flip_to_back_outlined,
            ),
            label: Text(
              _showFlashcardAnswer ? 'Show question' : 'Reveal answer',
            ),
          ),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _flashcardIndex == 0
                  ? null
                  : () => setState(() {
                      _flashcardIndex--;
                      _showFlashcardAnswer = false;
                    }),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Previous'),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: _flashcardIndex == cards.length - 1
                  ? null
                  : () => setState(() {
                      _flashcardIndex++;
                      _showFlashcardAnswer = false;
                    }),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Next'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Study studio'),
      actions: [
        IconButton(
          tooltip: 'Generate another study aid',
          onPressed: _loading || _result == null ? null : _generate,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [AppColors.primary, Color(0xFF18314F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'AI-POWERED STUDY',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Study smarter',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.courseName,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.auto_awesome, color: Colors.white70, size: 38),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.menu_book_outlined,
                color: AppColors.primaryLight,
                size: 21,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.material['title']?.toString() ?? 'Course material',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      widget.material['filename']?.toString() ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Choose a study mode',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final tool in const [
              ('summary', 'Summary', Icons.subject_outlined),
              ('quiz', 'Quiz', Icons.quiz_outlined),
              ('flashcards', 'Cards', Icons.style_outlined),
            ]) ...[
              if (tool != const ('summary', 'Summary', Icons.subject_outlined))
                const SizedBox(width: 9),
              Expanded(
                child: _StudyModeCard(
                  label: tool.$2,
                  icon: tool.$3,
                  selected: _tool == tool.$1,
                  enabled: !_loading,
                  onTap: () => _selectTool(tool.$1),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _loading ? null : _generate,
            icon: _loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(
              _loading ? 'Creating your study set…' : 'Generate study set',
            ),
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, color: AppColors.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_result != null) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              Text(
                'Your study set',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              Icon(Icons.check_circle, color: AppColors.teal, size: 19),
              const SizedBox(width: 6),
              Text(
                'Ready',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.teal,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: _resultView(),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lock_outline, size: 16, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'This material is sent to OpenRouter to create your study aid.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _StudyModeCard extends StatelessWidget {
  const _StudyModeCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    decoration: BoxDecoration(
      color: selected
          ? AppColors.primary.withValues(alpha: .2)
          : AppColors.surface,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(
        color: selected ? AppColors.primaryLight : AppColors.outline,
        width: selected ? 1.5 : 1,
      ),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(
            children: [
              Icon(
                icon,
                color: selected ? AppColors.primaryLight : AppColors.muted,
              ),
              const SizedBox(height: 7),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _QuizOption extends StatelessWidget {
  const _QuizOption({
    required this.label,
    required this.text,
    required this.selected,
    required this.correct,
    required this.incorrect,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String text;
  final bool selected;
  final bool correct;
  final bool incorrect;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = correct
        ? AppColors.teal
        : incorrect
        ? AppColors.error
        : selected
        ? AppColors.primaryLight
        : AppColors.outline;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: selected || correct
            ? color.withValues(alpha: .12)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color,
          width: selected || correct || incorrect ? 1.4 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .16),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
                if (correct)
                  const Icon(
                    Icons.check_circle,
                    color: AppColors.teal,
                    size: 20,
                  )
                else if (incorrect)
                  const Icon(Icons.cancel, color: AppColors.error, size: 20)
                else if (selected)
                  const Icon(
                    Icons.radio_button_checked,
                    color: AppColors.primaryLight,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultIcon extends StatelessWidget {
  const _ResultIcon({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: AppColors.primaryLight, size: 18),
      const SizedBox(width: 8),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          letterSpacing: 1,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryLight,
        ),
      ),
    ],
  );
}

class StudentLearningMaterialsScreen extends StatelessWidget {
  const StudentLearningMaterialsScreen({
    super.key,
    required this.api,
    required this.offerings,
  });

  final ApiClient api;
  final List offerings;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Learning materials')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: offerings.isEmpty
          ? const [ListTile(title: Text('No enrolled courses found.'))]
          : offerings.map((row) {
              final offering = Map<String, dynamic>.from(row);
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(offering['course_title']?.toString() ?? 'Course'),
                  subtitle: Text(
                    '${offering['course_code']} · Section ${offering['section']}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CourseMaterialsScreen(
                        api: api,
                        offeringId: offering['id'] as int,
                        courseName:
                            '${offering['course_code']} · ${offering['course_title']}',
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
    ),
  );
}
