class VaultEntry {
  const VaultEntry({
    required this.id,
    required this.siteName,
    required this.username,
    required this.password,
    required this.website,
    required this.notes,
    required this.category,
    required this.isFavorite,
    required this.strengthScore,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String siteName;
  final String username;
  final String password;
  final String website;
  final String notes;
  final String category;
  final bool isFavorite;
  final int strengthScore;
  final DateTime createdAt;
  final DateTime updatedAt;

  VaultEntry copyWith({
    String? id,
    String? siteName,
    String? username,
    String? password,
    String? website,
    String? notes,
    String? category,
    bool? isFavorite,
    int? strengthScore,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return VaultEntry(
      id: id ?? this.id,
      siteName: siteName ?? this.siteName,
      username: username ?? this.username,
      password: password ?? this.password,
      website: website ?? this.website,
      notes: notes ?? this.notes,
      category: category ?? this.category,
      isFavorite: isFavorite ?? this.isFavorite,
      strengthScore: strengthScore ?? this.strengthScore,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
