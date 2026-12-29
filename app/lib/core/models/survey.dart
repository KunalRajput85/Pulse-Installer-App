/// Radar survey form models: pages -> controls, with validations and skip
/// logic. Mirrors "Part 2: Survey forms" of the Radar documentation.
library;

/// Control types (`optype`) from the Radar spec. Values that are planned for a
/// later phase are still enumerated so JSON referencing them parses cleanly;
/// the renderer decides which are interactive vs. shown as "coming soon".
enum OpType {
  label(0),
  radio(1),
  checkbox(2),
  rating(3),
  input(4),
  dropdown(5),
  imageUpload(6),
  datePicker(7),
  timePicker(8),
  videoUpload(9),
  signature(10),
  barcode(11),
  qrCode(12),
  grid(13),
  descriptionBox(14),
  reserved15(15),
  reserved16(16),
  singleImage(17),
  videoPlayback(18),
  audioPlayback(19),
  audioUpload(20),
  multiImage(21),
  voiceRecording(22),
  dependentDropdown(23),
  webview(24),
  toggle(25),
  chipSingle(26),
  chipMulti(27);

  final int code;
  const OpType(this.code);

  static OpType fromCode(int c) =>
      OpType.values.firstWhere((e) => e.code == c, orElse: () => OpType.label);
}

/// Validation rules attached to a control (see the Radar validations table).
class Validations {
  /// 0 = optional, 1 = mandatory, 2 = all-mandatory (grid).
  final int mandatory;

  /// Min/max character length, parsed from a "min-max" string.
  final int minLen;
  final int maxLen;

  /// Validation type (regex family), 1..20. 0 = none.
  final int vtype;

  /// Keypad type: 1 numeric, 2 alphanumeric.
  final int keypadType;

  /// Numeric min/max value (for rating/number controls).
  final num? minValue;
  final num? maxValue;

  /// Grid only (optional): when 1, EVERY cell of the grid must be filled to
  /// pass. Omit the key (or set 0) to keep the grid lenient. Add it as
  /// `"gridRequireAll": 1` inside the control's `validations`.
  final int gridRequireAll;

  const Validations({
    this.mandatory = 0,
    this.minLen = 0,
    this.maxLen = 1000,
    this.vtype = 0,
    this.keypadType = 2,
    this.minValue,
    this.maxValue,
    this.gridRequireAll = 0,
  });

  bool get isMandatory => mandatory >= 1;

  /// True when a grid requires every cell filled (see [gridRequireAll]).
  bool get requireAllGridCells => gridRequireAll == 1;

  factory Validations.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const Validations();
    int minLen = 0, maxLen = 1000;
    final lenRaw = j['len'];
    if (lenRaw is String && lenRaw.contains('-')) {
      final parts = lenRaw.split('-');
      minLen = int.tryParse(parts[0].trim()) ?? 0;
      maxLen = int.tryParse(parts[1].trim()) ?? 1000;
    }
    return Validations(
      mandatory: (j['mn'] as num?)?.toInt() ?? 0,
      minLen: minLen,
      maxLen: maxLen,
      vtype: (j['vtype'] as num?)?.toInt() ?? 0,
      keypadType: (j['dtype'] as num?)?.toInt() ?? 2,
      minValue: j['min'] as num?,
      maxValue: j['max'] as num?,
      gridRequireAll: (j['gridRequireAll'] as num?)?.toInt() ?? 0,
    );
  }
}

/// JSON-driven conditional visibility for a control. The control is shown only
/// when another control on the SAME page has a matching answer. Configure it in
/// the control's JSON:
///
/// ```json
/// "visibleWhen": { "controlId": 2, "equals": "Shutter" }
/// "visibleWhen": { "controlId": 2, "in": ["Shutter", "Kiosk"] }
/// ```
///
/// `controlId` is the id (as written in the JSON) of the controlling control;
/// this control appears when that control's selected value is one of the listed
/// values. A missing/invalid condition fails open (the control stays visible).
class VisibleWhen {
  final int controlId; // wireId of the controlling control (same page)
  final List<String> values; // show when the controlling answer is one of these

  const VisibleWhen({required this.controlId, required this.values});

  bool matches(String? answer) {
    if (answer == null || answer.trim().isEmpty) return false;
    final a = answer.trim();
    return values.any((v) => v.trim() == a);
  }

  static VisibleWhen? fromJson(dynamic v) {
    if (v is! Map) return null;
    final idRaw = v['controlId'] ?? v['control_id'] ?? v['id'] ?? v['dependsOn'];
    final id = (idRaw is num) ? idRaw.toInt() : int.tryParse('${idRaw ?? ''}');
    if (id == null) return null;
    final vals = <String>[];
    final eq = v['equals'] ?? v['value'] ?? v['eq'];
    if (eq != null) vals.add(eq.toString());
    final inList = v['in'] ?? v['values'] ?? v['oneOf'];
    if (inList is List) {
      vals.addAll(inList.map((e) => e.toString()));
    } else if (inList is String) {
      vals.addAll(
          inList.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }
    if (vals.isEmpty) return null;
    return VisibleWhen(controlId: id, values: vals);
  }
}

/// A single form control on a survey page.
/// Config for a computed "area" display control (`areaCalc`): shows
/// width * height. Two source shapes are supported:
///  - PAIR : two separate number inputs, by their JSON ids
///           `{ "widthId": 2, "heightId": 3 }`
///  - GRID : two cells of ONE grid control (optype 13), by column (and
///           optional row) name
///           `{ "gridId": 3, "widthCol": "Width", "heightCol": "Height",
///              "row": "Size" }`
class AreaCalc {
  final int? widthId;   // PAIR: width input control id
  final int? heightId;  // PAIR: height input control id
  final int? gridId;    // GRID: the grid control id
  final String? widthCol;
  final String? heightCol;
  final String? row;    // GRID: optional row name (else first matching row)
  final String unit;
  final int decimals;
  final String? label;

  const AreaCalc({
    this.widthId,
    this.heightId,
    this.gridId,
    this.widthCol,
    this.heightCol,
    this.row,
    this.unit = 'Sq.ft',
    this.decimals = 2,
    this.label,
  });

  bool get isGrid =>
      gridId != null && widthCol != null && heightCol != null;
  bool get isPair => widthId != null && heightId != null;

  static int? _toInt(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static AreaCalc? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final ac = AreaCalc(
      widthId: _toInt(j['widthId']),
      heightId: _toInt(j['heightId']),
      gridId: _toInt(j['gridId'] ?? j['grid']),
      widthCol: j['widthCol']?.toString(),
      heightCol: j['heightCol']?.toString(),
      row: j['row']?.toString(),
      unit: (j['unit'] ?? 'Sq.ft').toString(),
      decimals: _toInt(j['decimals']) ?? 2,
      label: j['label']?.toString(),
    );
    return (ac.isGrid || ac.isPair) ? ac : null;
  }
}

class Control {
  /// Globally-unique INTERNAL key, namespaced by the page id (see [fromJson]).
  /// Used to key the controller's answers/photos/errors maps. Control ids are
  /// only unique WITHIN a page, so this prevents a control on page 2 from
  /// clobbering a same-id control on page 1.
  final int id;

  /// The control's own id EXACTLY as written in the JSON. This is what the
  /// submission sends as `quesId`, so the backend sees the ids from the config,
  /// grouped per page — never the namespaced internal key.
  final int wireId;

  final OpType opType;

  /// Label text per language code. A JSON `label` may be a plain string
  /// (`"Site name"`) or a map (`{"en":"Site name","hi":"साइट का नाम"}`).
  /// A plain string is stored under the `'*'` key and shown for every language.
  final Map<String, String> labels;
  final Validations validations;
  final Map<String, String> validationMsgs;

  /// Options for radio/checkbox/dropdown, split from a ";"-separated string.
  final List<String> options;

  // Grid
  final List<String> rows;
  final List<String> cols;

  // Skip logic
  final bool skip;
  /// Dependent dropdown only: when the JSON control has `is_refresh`, the
  /// dependent-dropdown options are re-fetched after a submit (see AppState).
  final bool refreshOnSubmit;
  final List<String> skipLogic; // page ids per option index

  // Media
  final String? file;
  final int camType; // 1 front, 2 back
  final bool allowMultiple;
  final int subtype; // caption capture mode on photos

  // Dependent dropdown
  final int? dependsOn; // control id this depends on

  /// Optional JSON-driven conditional visibility (see [VisibleWhen]).
  final VisibleWhen? visibleWhen;
  final String? dataUrl; // per-dropdown API url (Radar Phase 2)

  /// The offline-dropdown tree key this cascading dropdown reads from. This is
  /// USER-DEFINED in the JSON (`dependentDropdownKey`, e.g. "adgramList") and is
  /// matched against the `key` field of the offline-dropdown API response — it
  /// is never hard-coded in the app.
  final String? dependentKey;

  /// One label per cascade level (`dependentDropdownLabel`). Each entry may be a
  /// plain string or a `{lang: text}` map, resolved via [dependentLabelAt].
  final List<Map<String, String>> dependentLabels;

  /// One "please select" error/hint per cascade level (`dependentDropdownErrMsg`).
  final List<Map<String, String>> dependentErrMsgs;

  /// The cascade level (1-based) at which the `otherDetails` card/table is shown
  /// AND up to which the cascade is required. From `showOtherDetailsLevel`
  /// (`[{ "showlevel": 1 }]`) or a plain `showlevel`/`showLevel`. When null the
  /// dropdown behaves as before (require to the leaf; show the deepest node's
  /// details).
  final int? showLevel;

  /// Dependent dropdown only: 1-based cascade levels that show a searchable
  /// picker instead of a plain dropdown. JSON: `"searchLevels": [2]` (array or
  /// ";"-joined). Empty = no search on any level.
  final List<int> searchLevels;

  /// Dependent dropdown only: when true, show a "View route on Map" button once
  /// a selected option carries geo (lt/lg) in its otherDetails — tapping it
  /// opens Google Maps directions to that location. JSON: `"showMapIcon": true`.
  final bool showMapIcon;

  /// Dependent dropdown only: how many nearest towns to list under the selected
  /// option (by lt/lg distance). JSON `"showNearbyTowns": true` (=2) or a number.
  /// 0 = off.
  final int nearbyTownsCount;

  /// When true (JSON `"image_mark": 1`), the field user can draw / mark on a
  /// captured photo before it is saved; the marks are burned into the image.
  final bool imageMark;

  /// When true (JSON `"retainValue": 1`), this control keeps its last submitted
  /// value pre-filled in the next capture (see AppState.saveRetainedValues /
  /// seedRetainedValues). Best for simple fields (text / number / single value).
  final bool retainValue;

  /// Computed area display config (`areaCalc`): shows width * height.
  final AreaCalc? areaCalc;

  // Numeric
  final num? min;
  final num? max;

  const Control({
    required this.id,
    required this.wireId,
    required this.opType,
    required this.labels,
    required this.validations,
    this.validationMsgs = const {},
    this.options = const [],
    this.rows = const [],
    this.cols = const [],
    this.skip = false,
    this.refreshOnSubmit = false,
    this.skipLogic = const [],
    this.file,
    this.camType = 1,
    this.allowMultiple = false,
    this.subtype = 0,
    this.dependsOn,
    this.visibleWhen,
    this.dataUrl,
    this.dependentKey,
    this.dependentLabels = const [],
    this.dependentErrMsgs = const [],
    this.showLevel,
    this.searchLevels = const [],
    this.showMapIcon = false,
    this.nearbyTownsCount = 0,
    this.imageMark = false,
    this.retainValue = false,
    this.areaCalc,
    this.min,
    this.max,
  });

  /// Builds the validations map for [Validations.fromJson], folding in the
  /// control-level `dtype` (numeric/alphanumeric keypad) which the JSON places
  /// as a sibling of `validations`, not inside it.
  static Map<String, dynamic>? _valMap(Map<String, dynamic> j) {
    final raw = j['validations'];
    final dtype = j['dtype'];
    if (raw == null && dtype == null) return null;
    final m = raw == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(raw as Map);
    if (dtype != null && m['dtype'] == null) m['dtype'] = dtype;
    return m;
  }

  /// Truthy check for JSON flag keys (1 / "1" / true / "true").
  static bool _flag(dynamic v) =>
      v == true || v == 1 || v == '1' || (v is String && v.toLowerCase() == 'true');

  /// Parses `showNearbyTowns` into a count (true -> 2, a number -> itself).
  static int _nearbyCount(dynamic v) {
    if (v == true) return 2;
    if (v is num) return v.toInt();
    if (v is String) {
      final t = v.trim().toLowerCase();
      if (t == 'true') return 2;
      final n = int.tryParse(t);
      if (n != null) return n;
    }
    return 0;
  }

  /// Parses a list of positive ints from a JSON array or ";"-joined string.
  static List<int> _intList(dynamic v) {
    Iterable<String> parts;
    if (v is List) {
      parts = v.map((e) => e.toString());
    } else if (v is String) {
      parts = v.split(';');
    } else {
      return const [];
    }
    final out = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p.trim());
      if (n != null && n > 0) out.add(n);
    }
    return out;
  }

  static List<String> _split(dynamic v) {
    // Accept BOTH a JSON array (["Height","Width"]) and a legacy ';'-joined
    // string ("Height;Width"). optRow/optCol/optList/skipLogic may arrive in
    // either shape; treating an array as "not a string" silently emptied grids.
    if (v is List) {
      return v.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    if (v is String && v.trim().isNotEmpty) {
      return v.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  /// Parses a `label` node that may be a plain string or a `{lang: text}` map.
  static Map<String, String> _labels(dynamic v) {
    if (v is Map) {
      final m = <String, String>{};
      v.forEach((k, val) => m[k.toString()] = val.toString());
      return m;
    }
    if (v is String) return {'*': v};
    return const {'*': ''};
  }

  /// Returns the label for [lang], falling back to the language-agnostic
  /// `'*'` entry, then English, then the first available translation.
  String labelFor(String lang) {
    return labels[lang] ??
        labels['*'] ??
        labels['en'] ??
        (labels.isNotEmpty ? labels.values.first : '');
  }

  /// Language-agnostic default (used where no active language is available).
  String get label => labelFor('*');

  /// Parses a list node (`dependentDropdownLabel`/`dependentDropdownErrMsg`)
  /// where each item is a plain string or a `{lang: text}` map.
  static List<Map<String, String>> _labelList(dynamic v) {
    if (v is List) return v.map((e) => _labels(e)).toList();
    return const [];
  }

  /// Resolves the cascade label for [level] in [lang], falling back to the
  /// language-agnostic entry, then English, then any available translation.
  String dependentLabelAt(int level, String lang) {
    if (level < 0 || level >= dependentLabels.length) return '';
    final m = dependentLabels[level];
    return m[lang] ??
        m['*'] ??
        m['en'] ??
        (m.isNotEmpty ? m.values.first : '');
  }

  /// Parses `showOtherDetailsLevel` (a `[{showlevel: N}]` list, a `{showlevel:N}`
  /// map, or a plain number) into a 1-based level, or null.
  static int? _showLevel(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    if (v is List && v.isNotEmpty) return _showLevel(v.first);
    if (v is Map) return _showLevel(v['showlevel'] ?? v['showLevel'] ?? v['level']);
    return null;
  }

  /// Resolves the "please select" message for [level] in [lang].
  String dependentErrAt(int level, String lang) {
    if (level < 0 || level >= dependentErrMsgs.length) return '';
    final m = dependentErrMsgs[level];
    return m[lang] ??
        m['*'] ??
        m['en'] ??
        (m.isNotEmpty ? m.values.first : '');
  }

  /// Namespace multiplier for building the unique internal [id] from
  /// (pageId, wireId). Larger than any realistic control id per page.
  static const int _pageKeyStride = 100000;

  factory Control.fromJson(Map<String, dynamic> j, {int pageId = 0}) {
    final msgs = <String, String>{};
    (j['validationsMsg'] as Map?)?.forEach((k, v) => msgs[k.toString()] = v.toString());
    final rawId = (j['id'] as num).toInt();
    return Control(
      // Namespaced by page so answers/photos/errors never collide across pages.
      id: pageId * _pageKeyStride + rawId,
      // The JSON's own control id, sent to the backend as `quesId`.
      wireId: rawId,
      opType: OpType.fromCode((j['optype'] as num?)?.toInt() ?? 0),
      labels: _labels(j['label']),
      validations: Validations.fromJson(_valMap(j)),
      validationMsgs: msgs,
      options: _split(j['optList']),
      rows: _split(j['optRow']),
      cols: _split(j['optCol']),
      skip: (j['skipFlag'] as num?)?.toInt() == 1,
      refreshOnSubmit: _flag(j['is_refresh']),
      skipLogic: _split(j['skipLogic']),
      file: j['file'],
      camType: (j['cam_type'] as num?)?.toInt() ?? 1,
      allowMultiple: (j['mul'] as num?)?.toInt() == 1,
      subtype: (j['subtype'] as num?)?.toInt() ?? 0,
      dependsOn: (j['dependsOn'] as num?)?.toInt(),
      visibleWhen: VisibleWhen.fromJson(j['visibleWhen']),
      dataUrl: j['dataUrl'],
      dependentKey: (j['dependentDropdownKey'] ?? j['dependentKey'])?.toString(),
      dependentLabels: _labelList(j['dependentDropdownLabel']),
      dependentErrMsgs: _labelList(j['dependentDropdownErrMsg']),
      showLevel: _showLevel(
          j['showOtherDetailsLevel'] ?? j['showlevel'] ?? j['showLevel']),
      searchLevels: _intList(j['searchLevels'] ?? j['dependentDropdownSearch']),
      showMapIcon: _flag(j['showMapIcon']),
      nearbyTownsCount: _nearbyCount(j['showNearbyTowns']),
      imageMark: _flag(j['image_mark'] ?? j['imageMark']),
      retainValue: _flag(j['retainValue'] ?? j['retain_value']),
      areaCalc: AreaCalc.fromJson(j['areaCalc']),
      min: j['min'] as num?,
      max: j['max'] as num?,
    );
  }
}

/// A survey page holding one or more controls.
class SurveyPage {
  final int id;

  /// Page title per language code — same rules as [Control.labels].
  final Map<String, String> titles;
  final List<Control> controls;

  /// When true (JSON `"end": 1`), the survey ends after this page (Submit),
  /// regardless of what pages follow in the array. Lets a branch terminate
  /// without a trailing skip control.
  final bool end;

  const SurveyPage({required this.id, required this.titles, required this.controls, this.end = false});

  String titleFor(String lang) {
    return titles[lang] ??
        titles['*'] ??
        titles['en'] ??
        (titles.isNotEmpty ? titles.values.first : '');
  }

  String get title => titleFor('*');

  factory SurveyPage.fromJson(Map<String, dynamic> j) {
    final pageId = (j['id'] as num).toInt();
    return SurveyPage(
      id: pageId,
      titles: Control._labels(j['title']),
      end: (j['end'] as num?)?.toInt() == 1,
      controls: (j['controls'] as List? ?? [])
          .map((c) =>
              Control.fromJson(Map<String, dynamic>.from(c), pageId: pageId))
          .toList(),
    );
  }
}

/// The complete configuration bundle the app runs on: appConfig + strings +
/// the survey pages.
class RadarBundle {
  final Map<String, dynamic> rawAppConfig;
  final Map<String, Map<String, String>> strings;
  final List<SurveyPage> forms;

  const RadarBundle({
    required this.rawAppConfig,
    required this.strings,
    required this.forms,
  });

  factory RadarBundle.fromJson(Map<String, dynamic> j) {
    final strings = <String, Map<String, String>>{};
    (j['strings'] as Map?)?.forEach((lang, kv) {
      final m = <String, String>{};
      (kv as Map).forEach((k, v) => m[k.toString()] = v.toString());
      strings[lang.toString()] = m;
    });
    return RadarBundle(
      rawAppConfig: Map<String, dynamic>.from(j['appConfig'] ?? {}),
      strings: strings,
      forms: (j['appForms'] as List? ?? [])
          .map((p) => SurveyPage.fromJson(Map<String, dynamic>.from(p)))
          .toList(),
    );
  }
}
