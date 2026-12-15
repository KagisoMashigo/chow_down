/// A run of lines under an optional heading: "For the sauce" and what goes in it.
/// Ingredients and method are both lists of these.
class Section {
  const Section(this.lines, {this.title});

  final String? title;
  final List<String> lines;

  Map<String, dynamic> toJson() => {'title': ?title, 'lines': lines};

  factory Section.fromJson(Map<String, dynamic> json) =>
      Section(_strings(json['lines']), title: json['title'] as String?);
}

class Recipe {
  const Recipe({
    required this.id,
    required this.title,
    required this.addedAt,
    required this.updatedAt,
    this.description = '',
    this.author,
    this.sourceName,
    this.sourceUrl,
    this.imageUrl,
    this.photo,
    this.prepMinutes,
    this.cookMinutes,
    this.totalMinutes,
    this.servings,
    this.ingredients = const [],
    this.method = const [],
    this.tags = const [],
    this.notes = '',
    this.favourite = false,
    this.cooked = const [],
  });

  final String id;
  final String title;
  final String description;
  final String? author;
  final String? sourceName;
  final String? sourceUrl;

  /// Where the photo came from, so another phone can fetch it too.
  final String? imageUrl;

  /// The file name of the copy kept on this phone. Never synced.
  final String? photo;

  final int? prepMinutes;
  final int? cookMinutes;
  final int? totalMinutes;
  final int? servings;
  final List<Section> ingredients;
  final List<Section> method;
  final List<String> tags;
  final String notes;
  final bool favourite;

  /// Every time it was cooked, oldest first.
  final List<DateTime> cooked;
  final DateTime addedAt;
  final DateTime updatedAt;

  int? get minutes {
    if (totalMinutes != null) return totalMinutes;
    final sum = (prepMinutes ?? 0) + (cookMinutes ?? 0);
    return sum == 0 ? null : sum;
  }

  List<String> get ingredientLines => [for (final s in ingredients) ...s.lines];
  List<String> get steps => [for (final s in method) ...s.lines];
  bool get canCook => steps.isNotEmpty;

  /// Nullable fields take a function, so they can also be cleared.
  Recipe copyWith({
    String? id,
    String? title,
    String? description,
    String? Function()? author,
    String? Function()? imageUrl,
    String? Function()? photo,
    int? Function()? prepMinutes,
    int? Function()? cookMinutes,
    int? Function()? totalMinutes,
    int? Function()? servings,
    List<Section>? ingredients,
    List<Section>? method,
    List<String>? tags,
    String? notes,
    bool? favourite,
    List<DateTime>? cooked,
    DateTime? addedAt,
    DateTime? updatedAt,
  }) => Recipe(
    id: id ?? this.id,
    title: title ?? this.title,
    description: description ?? this.description,
    author: author == null ? this.author : author(),
    sourceName: sourceName,
    sourceUrl: sourceUrl,
    imageUrl: imageUrl == null ? this.imageUrl : imageUrl(),
    photo: photo == null ? this.photo : photo(),
    prepMinutes: prepMinutes == null ? this.prepMinutes : prepMinutes(),
    cookMinutes: cookMinutes == null ? this.cookMinutes : cookMinutes(),
    totalMinutes: totalMinutes == null ? this.totalMinutes : totalMinutes(),
    servings: servings == null ? this.servings : servings(),
    ingredients: ingredients ?? this.ingredients,
    method: method ?? this.method,
    tags: tags ?? this.tags,
    notes: notes ?? this.notes,
    favourite: favourite ?? this.favourite,
    cooked: cooked ?? this.cooked,
    addedAt: addedAt ?? this.addedAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'author': ?author,
    'sourceName': ?sourceName,
    'sourceUrl': ?sourceUrl,
    'imageUrl': ?imageUrl,
    'photo': ?photo,
    'prepMinutes': ?prepMinutes,
    'cookMinutes': ?cookMinutes,
    'totalMinutes': ?totalMinutes,
    'servings': ?servings,
    'ingredients': [for (final s in ingredients) s.toJson()],
    'method': [for (final s in method) s.toJson()],
    'tags': tags,
    'notes': notes,
    'favourite': favourite,
    'cooked': [for (final d in cooked) d.toUtc().toIso8601String()],
    'addedAt': addedAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory Recipe.fromJson(Map<String, dynamic> json) => Recipe(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    author: json['author'] as String?,
    sourceName: json['sourceName'] as String?,
    sourceUrl: json['sourceUrl'] as String?,
    imageUrl: json['imageUrl'] as String?,
    photo: json['photo'] as String?,
    prepMinutes: (json['prepMinutes'] as num?)?.toInt(),
    cookMinutes: (json['cookMinutes'] as num?)?.toInt(),
    totalMinutes: (json['totalMinutes'] as num?)?.toInt(),
    servings: (json['servings'] as num?)?.toInt(),
    ingredients: _sections(json['ingredients']),
    method: _sections(json['method']),
    tags: _strings(json['tags']),
    notes: json['notes'] as String? ?? '',
    favourite: json['favourite'] as bool? ?? false,
    cooked: [for (final d in _strings(json['cooked'])) DateTime.parse(d)],
    addedAt: DateTime.parse(json['addedAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

List<String> _strings(Object? json) => [
  for (final item in json as List? ?? const []) item.toString(),
];

List<Section> _sections(Object? json) => [
  for (final item in json as List? ?? const [])
    Section.fromJson(Map<String, dynamic>.from(item as Map)),
];

/// Sections as plain text: a line ending in a colon starts a new one.
String sectionsToText(List<Section> sections) => [
  for (final s in sections) [if (s.title != null) '${s.title}:', ...s.lines].join('\n'),
].join('\n\n');

List<Section> sectionsFromText(String text) {
  final sections = <Section>[];
  String? title;
  var lines = <String>[];
  void close() {
    if (lines.isNotEmpty) sections.add(Section(lines, title: title));
    lines = [];
    title = null;
  }

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.endsWith(':') && line.length < 60) {
      close();
      title = line.substring(0, line.length - 1).trim();
    } else {
      lines.add(line);
    }
  }
  close();
  return sections;
}
