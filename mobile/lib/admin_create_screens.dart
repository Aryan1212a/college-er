import 'package:flutter/material.dart';

import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

enum AdminCreateKind {
  department,
  program,
  term,
  course,
  offering,
  notice,
  invoice,
}

class AdminCreateScreen extends StatefulWidget {
  const AdminCreateScreen({super.key, required this.api, required this.kind});

  final ApiClient api;
  final AdminCreateKind kind;

  @override
  State<AdminCreateScreen> createState() => _AdminCreateScreenState();
}

class _AdminCreateScreenState extends State<AdminCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _CreateConfig _config = _configFor(widget.kind);
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, Object?> _values = {};
  final Map<String, List<_FormOption>> _options = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final field in _config.fields) {
      _values[field.name] = field.initialValue;
      if (field.type == _FieldType.text ||
          field.type == _FieldType.integer ||
          field.type == _FieldType.decimal) {
        _controllers[field.name] = TextEditingController(
          text: field.initialValue?.toString() ?? '',
        );
      }
    }
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fields = _config.fields
          .where((field) => field.optionsPath != null)
          .toList();
      final responses = await Future.wait(
        fields.map((field) => widget.api.get(field.optionsPath!)),
      );
      if (!mounted) return;
      for (var i = 0; i < fields.length; i++) {
        final field = fields[i];
        _options[field.name] = (responses[i] as List)
            .where((row) => field.optionFilter?.call(row) ?? true)
            .map((row) => _FormOption(row['id'], field.optionLabel!(row)))
            .toList();
      }
      setState(() => _loading = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{};
      for (final field in _config.fields) {
        final value = _values[field.name];
        body[field.name] = switch (field.type) {
          _FieldType.text => _textValue(field),
          _FieldType.integer => int.parse(_controllers[field.name]!.text),
          _FieldType.decimal => double.parse(_controllers[field.name]!.text),
          _FieldType.date => _formatDate(value as DateTime),
          _FieldType.choice => value,
        };
      }
      await widget.api.post(_config.endpoint, body);
      if (!mounted) return;
      showSuccessSnackBar(context, _config.successMessage);
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _textValue(_FormField field) {
    final value = _controllers[field.name]!.text.trim();
    return value.isEmpty ? null : value;
  }

  String? _validate(_FormField field, String? raw) {
    final value = raw?.trim() ?? '';
    if (field.required && value.isEmpty) return 'Required';
    if (value.isEmpty) return null;
    if (field.minLength != null && value.length < field.minLength!) {
      return 'Enter at least ${field.minLength} characters';
    }
    if (field.type == _FieldType.integer || field.type == _FieldType.decimal) {
      final number = field.type == _FieldType.integer
          ? int.tryParse(value)
          : double.tryParse(value);
      if (number == null || (number is double && !number.isFinite)) {
        return 'Enter a valid number';
      }
      if (field.min != null &&
          (field.minExclusive ? number <= field.min! : number < field.min!)) {
        return 'Must be ${field.minExclusive ? 'greater than' : 'at least'} ${field.min}';
      }
      if (field.max != null && number > field.max!) {
        return 'Must be ${field.max} or less';
      }
    }
    return null;
  }

  String? _validateDate(_FormField field, DateTime? value) {
    if (field.required && value == null) return 'Choose a date';
    if (value == null || widget.kind != AdminCreateKind.term) return null;
    final start = _values['starts_on'] as DateTime?;
    final end = _values['ends_on'] as DateTime?;
    if (field.name == 'starts_on' && end != null && !end.isAfter(value)) {
      return 'Start date must be before the end date';
    }
    if (field.name == 'ends_on' && start != null && !value.isAfter(start)) {
      return 'End date must be after the start date';
    }
    return null;
  }

  Future<void> _pickDate(
    _FormField field,
    FormFieldState<DateTime> state,
  ) async {
    final date = await showDatePicker(
      context: context,
      initialDate: state.value ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setState(() {
      _values[field.name] = date;
      state.didChange(date);
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_config.title)),
    body: _loading
        ? const LoadingState()
        : _error != null &&
              _options.isEmpty &&
              _config.fields.any((field) => field.optionsPath != null)
        ? ErrorState(message: _error!, onRetry: _loadOptions)
        : SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: EdgeInsets.all(
                  constraints.maxWidth < 400 ? AppSpacing.lg : AppSpacing.xl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          PageHeader(
                            title: _config.title,
                            subtitle: _config.subtitle,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const SectionHeader('Details'),
                          const SizedBox(height: AppSpacing.md),
                          for (final field in _config.fields) ...[
                            _buildField(field),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (_error != null) ...[
                            Text(
                              _error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          FilledButton.icon(
                            onPressed: _saving ? null : _submit,
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined),
                            label: Text(
                              _saving ? 'Saving…' : _config.submitLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
  );

  Widget _buildField(_FormField field) => switch (field.type) {
    _FieldType.text ||
    _FieldType.integer ||
    _FieldType.decimal => TextFormField(
      controller: _controllers[field.name],
      decoration: InputDecoration(labelText: field.label),
      keyboardType: switch (field.type) {
        _FieldType.integer => TextInputType.number,
        _FieldType.decimal => const TextInputType.numberWithOptions(
          decimal: true,
        ),
        _ => TextInputType.text,
      },
      minLines: field.multiline ? 3 : 1,
      maxLines: field.multiline ? 6 : 1,
      maxLength: field.maxLength,
      validator: (value) => _validate(field, value),
    ),
    _FieldType.date => FormField<DateTime>(
      initialValue: _values[field.name] as DateTime?,
      validator: (value) => _validateDate(field, value),
      builder: (state) => InputDecorator(
        decoration: InputDecoration(
          labelText: field.label,
          errorText: state.errorText,
        ),
        child: InkWell(
          onTap: _saving ? null : () => _pickDate(field, state),
          child: Row(
            children: [
              const Icon(Icons.calendar_month_outlined),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  state.value == null
                      ? 'Choose date'
                      : _formatDate(state.value!),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    _FieldType.choice => DropdownButtonFormField<Object?>(
      initialValue: _values[field.name],
      isExpanded: true,
      decoration: InputDecoration(labelText: field.label),
      hint: field.required ? null : const Text('Unassigned'),
      items: [
        if (!field.required)
          const DropdownMenuItem<Object?>(
            value: null,
            child: Text('Unassigned'),
          ),
        ...field.staticOptions.map(
          (option) => DropdownMenuItem<Object?>(
            value: option.value,
            child: Text(
              option.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        ...(_options[field.name] ?? []).map(
          (option) => DropdownMenuItem<Object?>(
            value: option.value,
            child: Text(
              option.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
      validator: (value) {
        if (!field.required || value != null) return null;
        if (_options[field.name]?.isEmpty ?? false) {
          return field.emptyOptionsMessage ?? 'No options available';
        }
        return 'Choose an option';
      },
      onChanged: _saving
          ? null
          : (value) => setState(() => _values[field.name] = value),
    ),
  };
}

String _formatDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

_CreateConfig _configFor(AdminCreateKind kind) => switch (kind) {
  AdminCreateKind.department => _CreateConfig(
    title: 'Create Department',
    subtitle: 'Add a department to this college.',
    endpoint: '/api/v1/departments',
    submitLabel: 'Create department',
    successMessage: 'Department created',
    fields: [
      _FormField('code', 'Department code', minLength: 2, maxLength: 20),
      _FormField('name', 'Department name', minLength: 2, maxLength: 150),
    ],
  ),
  AdminCreateKind.program => _CreateConfig(
    title: 'Create Academic Program',
    subtitle: 'Create a program under one of your departments.',
    endpoint: '/api/v1/programs',
    submitLabel: 'Create program',
    successMessage: 'Academic program created',
    fields: [
      _FormField.choice(
        'department_id',
        'Department',
        optionsPath: '/api/v1/departments',
        optionLabel: (row) => '${row['code']} · ${row['name']}',
        emptyOptionsMessage: 'Create a department first',
      ),
      _FormField('code', 'Program code', minLength: 2, maxLength: 20),
      _FormField('name', 'Program name', minLength: 2, maxLength: 150),
      _FormField(
        'duration_years',
        'Duration in years',
        type: _FieldType.integer,
        initialValue: 4,
        min: 1,
        max: 10,
      ),
    ],
  ),
  AdminCreateKind.term => _CreateConfig(
    title: 'Create Academic Term',
    subtitle: 'Set the name and date range for an academic term.',
    endpoint: '/api/v1/terms',
    submitLabel: 'Create term',
    successMessage: 'Academic term created',
    fields: [
      _FormField('name', 'Term name', minLength: 2, maxLength: 80),
      _FormField.date('starts_on', 'Start date'),
      _FormField.date('ends_on', 'End date'),
    ],
  ),
  AdminCreateKind.course => _CreateConfig(
    title: 'Create Course',
    subtitle: 'Add a course to a department catalog.',
    endpoint: '/api/v1/courses',
    submitLabel: 'Create course',
    successMessage: 'Course created',
    fields: [
      _FormField.choice(
        'department_id',
        'Department',
        optionsPath: '/api/v1/departments',
        optionLabel: (row) => '${row['code']} · ${row['name']}',
        emptyOptionsMessage: 'Create a department first',
      ),
      _FormField('code', 'Course code', minLength: 2, maxLength: 20),
      _FormField('title', 'Course title', minLength: 2, maxLength: 200),
      _FormField(
        'credits',
        'Credits',
        type: _FieldType.decimal,
        min: 0,
        minExclusive: true,
        max: 30,
      ),
    ],
  ),
  AdminCreateKind.offering => _CreateConfig(
    title: 'Create Course Offering',
    subtitle: 'Schedule a course section for an academic term.',
    endpoint: '/api/v1/offerings',
    submitLabel: 'Create offering',
    successMessage: 'Course offering created',
    fields: [
      _FormField.choice(
        'course_id',
        'Course',
        optionsPath: '/api/v1/courses',
        optionLabel: (row) => '${row['code']} · ${row['title']}',
        emptyOptionsMessage: 'Create a course first',
      ),
      _FormField.choice(
        'term_id',
        'Academic term',
        optionsPath: '/api/v1/terms',
        optionLabel: (row) => row['name'].toString(),
        emptyOptionsMessage: 'Create an academic term first',
      ),
      _FormField.choice(
        'faculty_id',
        'Faculty',
        optionsPath: '/api/v1/users',
        optionFilter: (row) =>
            row['role'] == 'faculty' && row['active'] == true,
        optionLabel: (row) => '${row['full_name']} · ${row['email']}',
      ),
      _FormField('section', 'Section', initialValue: 'A', maxLength: 20),
      _FormField('room', 'Room (optional)', required: false, maxLength: 60),
      _FormField(
        'capacity',
        'Capacity',
        type: _FieldType.integer,
        initialValue: 40,
        min: 1,
        max: 1000,
      ),
    ],
  ),
  AdminCreateKind.notice => _CreateConfig(
    title: 'Create College Notice',
    subtitle: 'Publish a notice to an audience in this college.',
    endpoint: '/api/v1/notices',
    submitLabel: 'Publish notice',
    successMessage: 'Notice published',
    fields: [
      _FormField('title', 'Title', minLength: 2, maxLength: 200),
      _FormField(
        'body',
        'Notice text',
        minLength: 1,
        maxLength: 20000,
        multiline: true,
      ),
      _FormField.choice(
        'audience',
        'Audience',
        initialValue: 'all',
        staticOptions: const [
          _FormOption('all', 'Everyone'),
          _FormOption('faculty', 'Faculty'),
          _FormOption('student', 'Students'),
          _FormOption('registrar', 'Registrars'),
        ],
      ),
    ],
  ),
  AdminCreateKind.invoice => _CreateConfig(
    title: 'Issue Student Invoice',
    subtitle: 'Create an invoice for a student and academic term.',
    endpoint: '/api/v1/invoices',
    submitLabel: 'Issue invoice',
    successMessage: 'Invoice issued',
    fields: [
      _FormField.choice(
        'student_id',
        'Student',
        optionsPath: '/api/v1/users',
        optionFilter: (row) => row['role'] == 'student',
        optionLabel: (row) => '${row['full_name']} · ${row['email']}',
        emptyOptionsMessage: 'Create a student account first',
      ),
      _FormField.choice(
        'term_id',
        'Academic term',
        optionsPath: '/api/v1/terms',
        optionLabel: (row) => row['name'].toString(),
        emptyOptionsMessage: 'Create an academic term first',
      ),
      _FormField('description', 'Description', minLength: 2, maxLength: 200),
      _FormField(
        'amount',
        'Amount',
        type: _FieldType.decimal,
        min: 0,
        minExclusive: true,
        max: 1000000000,
      ),
      _FormField.date('due_on', 'Due date'),
    ],
  ),
};

enum _FieldType { text, integer, decimal, date, choice }

class _CreateConfig {
  const _CreateConfig({
    required this.title,
    required this.subtitle,
    required this.endpoint,
    required this.submitLabel,
    required this.successMessage,
    required this.fields,
  });

  final String title;
  final String subtitle;
  final String endpoint;
  final String submitLabel;
  final String successMessage;
  final List<_FormField> fields;
}

class _FormField {
  const _FormField(
    this.name,
    this.label, {
    this.type = _FieldType.text,
    this.required = true,
    this.initialValue,
    this.minLength,
    this.maxLength,
    this.min,
    this.max,
    this.minExclusive = false,
    this.multiline = false,
  }) : optionsPath = null,
       optionLabel = null,
       optionFilter = null,
       emptyOptionsMessage = null,
       staticOptions = const [];

  const _FormField.choice(
    this.name,
    this.label, {
    this.initialValue,
    this.optionsPath,
    this.optionLabel,
    this.optionFilter,
    this.emptyOptionsMessage,
    this.staticOptions = const [],
  }) : type = _FieldType.choice,
       required = true,
       minLength = null,
       maxLength = null,
       min = null,
       max = null,
       minExclusive = false,
       multiline = false;

  const _FormField.date(this.name, this.label)
    : type = _FieldType.date,
      required = true,
      initialValue = null,
      minLength = null,
      maxLength = null,
      min = null,
      max = null,
      minExclusive = false,
      multiline = false,
      optionsPath = null,
      optionLabel = null,
      optionFilter = null,
      emptyOptionsMessage = null,
      staticOptions = const [];

  final String name;
  final String label;
  final _FieldType type;
  final bool required;
  final Object? initialValue;
  final int? minLength;
  final int? maxLength;
  final num? min;
  final num? max;
  final bool minExclusive;
  final bool multiline;
  final String? optionsPath;
  final String Function(Map<String, dynamic>)? optionLabel;
  final bool Function(Map<String, dynamic>)? optionFilter;
  final String? emptyOptionsMessage;
  final List<_FormOption> staticOptions;
}

class _FormOption {
  const _FormOption(this.value, this.label);

  final Object? value;
  final String label;
}
