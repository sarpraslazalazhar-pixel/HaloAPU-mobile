class CleaningTaskModel {
  final int id;
  final String name;
  final String? category;
  final String? description;
  final bool defaultPhotoRequired;
  final bool isRequired;

  const CleaningTaskModel({
    required this.id,
    required this.name,
    this.category,
    this.description,
    this.defaultPhotoRequired = false,
    this.isRequired = true,
  });

  factory CleaningTaskModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '') ?? 0;

    return CleaningTaskModel(
      id: id,
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString(),
      description: json['description']?.toString(),
      defaultPhotoRequired: json['default_photo_required'] == true,
      isRequired: json['is_required'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'description': description,
        'default_photo_required': defaultPhotoRequired,
        'is_required': isRequired,
      };
}
