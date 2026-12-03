import 'package:alimo/app/scope.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

// Images d'aliments (docs/design/NAVIGATION.md § 4) : la photo du produit,
// sinon la photo de sa catégorie de conservation, jamais une icône de frigo.

/// Photo de catégorie d'un aliment, d'après son nom (ou sa catégorie connue).
String foodImage(BuildContext context, String name, {String? careId}) {
  final guide = AppScope.of(context).action.guide;
  final id = careId ?? guide?.match(name)?.id;
  return 'assets/images/foods/${id ?? 'inconnu'}.jpg';
}

/// Vignette d'un aliment : photo du produit, sinon photo de catégorie.
class FoodThumb extends StatelessWidget {
  const new(
    this.name, {
    this.photo = '',
    this.careId,
    this.size = 39,
    super.key,
  });

  /// Vignette d'un lot.
  factory lot(Lot l, {double size = 39}) =>
      FoodThumb(l.name, photo: l.photo, careId: l.care?.id, size: size);

  final String name;
  final String photo;
  final String? careId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = ClipRRect(
      borderRadius: BorderRadius.circular(AlimoRadius.control),
      child: ColoredBox(
        color: Colors.white,
        child: Image.asset(
          foodImage(context, name, careId: careId),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SizedBox(
            width: size,
            height: size,
            child: const RowMark(Icons.restaurant_outlined),
          ),
        ),
      ),
    );
    if (photo.isEmpty) return asset;
    return ProductPhoto(photo, size: size, fallback: asset);
  }
}

/// Tuile d'action (planche 01.3) : une icône dans sa pastille, jamais une
/// photo de produit.
class ActionTile extends StatelessWidget {
  const new({
    required this.icon,
    required this.label,
    required this.caption,
    required this.onTap,
    this.peach = false,
    super.key,
  });
  final IconData icon;
  final String label;
  final String caption;
  final VoidCallback onTap;
  final bool peach;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AlimoRadius.list),
        side: const BorderSide(color: AlimoColors.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AlimoRadius.list),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              RowMark(icon, peach: peach),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AlimoText.rowTitle),
                    Text(
                      caption,
                      style: AlimoText.rowSub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
}
