import 'package:objectbox/objectbox.dart';

@Entity(uid: 2621355858066362497)
class Category {
  @Id()
  int id;
  String name;
  String? imageUrl;

  // P69 (owner, 2026-10-23): the category's own glyph, stored as a
  // stable key from the palette in widgets/category_icons.dart. Null =
  // the generic fallback. Photos still win over it on the pills.
  String? iconName;

  int displayOrder = 0;

  Category({
    this.id = 0,
    required this.name,
    this.imageUrl,
    this.iconName,
    this.displayOrder = 0,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'imageUrl': imageUrl,
      'iconName': iconName,
      'displayOrder': displayOrder,
    };
  }

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      name: json['name'] as String? ?? '',
      imageUrl: json['imageUrl'] as String?,
      iconName: json['iconName'] as String?,
      displayOrder: json['displayOrder'] as int? ?? 0,
    );
  }
}
