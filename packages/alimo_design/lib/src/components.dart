import 'dart:convert';

import 'package:alimo_design/src/tokens.dart';
import 'package:flutter/material.dart';

/// Image d'une recette ou d'un plat : un fichier de l'app, ou une photo du
/// foyer en `data:image/…;base64` (recettes personnelles, spec 007).
Widget localImage(
  String src, {
  required Widget fallback,
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  if (src.startsWith('data:')) {
    try {
      return Image.memory(
        base64Decode(src.substring(src.indexOf(',') + 1)),
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    } on FormatException {
      return fallback;
    }
  }
  return Image.asset(
    src,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => fallback,
  );
}

/// Web : l'app mobile centrée dans un cadre de 430 px (décision 0005).
class MobileFrame extends StatelessWidget {
  const new({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth <= 480) return child;
        return ColoredBox(
          color: AlimoColors.backdrop,
          child: Center(
            child: Container(
              width: 430,
              height: c.maxHeight > 940 ? 920 : c.maxHeight,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AlimoColors.surface,
                borderRadius: BorderRadius.circular(c.maxHeight > 940 ? 28 : 0),
                border: Border.all(color: AlimoColors.line),
              ),
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: Size(430, c.maxHeight > 940 ? 920 : c.maxHeight),
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bouton rond de l'en-tête.
class RoundIconButton extends StatelessWidget {
  const new({
    required this.icon,
    required this.onTap,
    required this.label,
    super.key,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AlimoColors.line),
            color: Colors.white,
          ),
          child: Icon(icon, size: 19, color: AlimoColors.ink),
        ),
      ),
    );
  }
}

/// Gabarit d'écran des planches : en-tête, grand titre, contenu, actions.
class AlimoScreen extends StatelessWidget {
  const new({
    required this.header,
    required this.children,
    this.title,
    this.subtitle,
    this.actions = const [],
    this.trailing,
    this.leading,
    this.onBack,
    this.showBack = true,
    this.bottomBar,
    super.key,
  });

  final String header;
  final String? title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? trailing;

  /// À la place du retour, sur les écrans racines (la loupe).
  final Widget? leading;
  final VoidCallback? onBack;
  final bool showBack;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: AlimoColors.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  if (leading != null && !(showBack && canPop))
                    leading!
                  else if (showBack && (canPop || onBack != null))
                    RoundIconButton(
                      icon: Icons.arrow_back,
                      label: 'Retour',
                      onTap: onBack ?? () => Navigator.of(context).maybePop(),
                    )
                  else
                    const SizedBox(width: 38),
                  Expanded(
                    child: Text(
                      header,
                      textAlign: TextAlign.center,
                      style: AlimoText.headerTitle,
                    ),
                  ),
                  trailing ?? const SizedBox(width: 38),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  if (title != null) Text(title!, style: AlimoText.screenTitle),
                  if (subtitle != null) ...[
                    const SizedBox(height: 7),
                    Text(subtitle!, style: AlimoText.subtitle),
                  ],
                  if (title != null) const SizedBox(height: 15),
                  ...children,
                ],
              ),
            ),
            if (actions.isNotEmpty)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 9, 20, 10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AlimoColors.line)),
                ),
                child: SafeArea(
                  top: false,
                  bottom: bottomBar == null,
                  child: Column(
                    children: [
                      for (final (i, a) in actions.indexed) ...[
                        if (i > 0) const SizedBox(height: 6),
                        a,
                      ],
                    ],
                  ),
                ),
              ),
            ?bottomBar,
          ],
        ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const new(this.label, {required this.onPressed, this.icon, super.key});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AlimoColors.forest,
          disabledBackgroundColor: AlimoColors.forest.withValues(alpha: 0.55),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AlimoRadius.control),
          ),
          textStyle: AlimoText.button,
        ),
        child: _ButtonLabel(label, icon),
      ),
    );
  }
}

class OutlineAction extends StatelessWidget {
  const new(
    this.label, {
    required this.onPressed,
    this.icon,
    this.expand = true,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: expand ? double.infinity : null,
      height: 44,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AlimoColors.forest,
          backgroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          side: const BorderSide(color: AlimoColors.forest, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AlimoRadius.control),
          ),
          textStyle: AlimoText.button.copyWith(fontSize: 12),
        ),
        child: _ButtonLabel(label, icon),
      ),
    );
  }
}

class _ButtonLabel extends StatelessWidget {
  const new(this.label, this.icon);
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center, maxLines: 2);
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 7),
        Flexible(child: text),
      ],
    );
  }
}

/// Deux boutons contour côte à côte.
class ActionPair extends StatelessWidget {
  const new(this.left, this.right, {super.key});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: left),
      const SizedBox(width: 6),
      Expanded(child: right),
    ],
  );
}

class GroupTitle extends StatelessWidget {
  const new(this.text, {this.trailing, super.key});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 7),
    child: Row(
      children: [
        Expanded(child: Text(text, style: AlimoText.group)),
        ?trailing,
      ],
    ),
  );
}

class QuietLink extends StatelessWidget {
  const new(this.label, {required this.onTap, super.key});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 43),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AlimoText.label.copyWith(color: AlimoColors.forest),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, size: 16, color: AlimoColors.forest),
        ],
      ),
    ),
  );
}

/// Liste encadrée de lignes séparées par un filet.
class RowList extends StatelessWidget {
  const new({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AlimoRadius.list),
        border: Border.all(color: AlimoColors.line),
      ),
      child: Column(
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0)
              const Divider(height: 1, thickness: 1, color: AlimoColors.line),
            c,
          ],
        ],
      ),
    );
  }
}

enum RowTone { plain, alert, ink }

/// Ligne de liste : vignette, titre, sous-titre, suffixe, chevron.
class AlimoRow extends StatelessWidget {
  const new({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.tone = RowTone.plain,
    this.chevron = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final RowTone tone;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final bg = switch (tone) {
      RowTone.alert => AlimoColors.peach,
      RowTone.ink => AlimoColors.sage,
      RowTone.plain => Colors.white,
    };
    return Material(
      color: bg,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 9)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: AlimoText.rowTitle),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(subtitle!, style: AlimoText.rowSub),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                if (chevron && onTap != null && trailing == null)
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Color(0xFF496357),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pastille d'icône carrée des lignes (sauge ou pêche).
class RowMark extends StatelessWidget {
  const new(this.icon, {this.peach = false, super.key});
  final IconData icon;
  final bool peach;

  @override
  Widget build(BuildContext context) => Container(
    width: 39,
    height: 39,
    decoration: BoxDecoration(
      color: peach ? AlimoColors.peach : AlimoColors.sage,
      borderRadius: BorderRadius.circular(AlimoRadius.control),
    ),
    child: Icon(
      icon,
      size: 19,
      color: peach ? const Color(0xFF75472D) : AlimoColors.iconSage,
    ),
  );
}

/// Vignette photo d'une ligne.
class PhotoThumb extends StatelessWidget {
  const new(this.asset, {this.size = 39, super.key});
  final String? asset;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AlimoRadius.control),
    child: asset == null
        ? const RowMark(Icons.restaurant_outlined)
        : localImage(
            asset!,
            width: size,
            height: size,
            fallback: const RowMark(Icons.restaurant_outlined),
          ),
  );
}

/// Photo d'un produit : adresse (Open Food Facts) ou image du foyer en
/// `data:image/…;base64`. Repli sur [fallback] si elle manque ou échoue.
class ProductPhoto extends StatelessWidget {
  const new(
    this.photo, {
    this.size = 39,
    this.fallback,
    this.fit = BoxFit.cover,
    super.key,
  });
  final String photo;
  final double? size;
  final Widget? fallback;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final fb = fallback ?? const RowMark(Icons.photo_outlined);
    if (photo.isEmpty) return fb;
    Widget img;
    if (photo.startsWith('data:')) {
      try {
        img = Image.memory(
          base64Decode(photo.substring(photo.indexOf(',') + 1)),
          width: size,
          height: size,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fb,
        );
      } on FormatException {
        return fb;
      }
    } else {
      img = Image.network(
        photo,
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, _, _) => fb,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AlimoRadius.control),
      child: ColoredBox(color: Colors.white, child: img),
    );
  }
}

class Note extends StatelessWidget {
  const new(this.text, {this.warm = false, super.key});
  final String text;
  final bool warm;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 9),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    decoration: BoxDecoration(
      color: warm ? AlimoColors.peach : AlimoColors.sage,
      borderRadius: BorderRadius.circular(AlimoRadius.note),
    ),
    child: Text(
      text,
      style: AlimoText.label.copyWith(
        color: warm ? AlimoColors.peachText : AlimoColors.sageText,
        height: 1.42,
      ),
    ),
  );
}

/// Sélecteur segmenté (Frigo / Placard / Congélateur).
class Segmented<T> extends StatelessWidget {
  const new({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    super.key,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    margin: const EdgeInsets.only(bottom: 11),
    decoration: BoxDecoration(
      color: AlimoColors.segment,
      borderRadius: BorderRadius.circular(AlimoRadius.note),
    ),
    child: Row(
      children: [
        for (final v in values)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v == selected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label(v),
                  style: AlimoText.label.copyWith(
                    fontWeight: v == selected
                        ? FontWeight.w800
                        : FontWeight.w700,
                    color: v == selected
                        ? AlimoColors.forest
                        : const Color(0xFF40584B),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Puces de choix (modes de capture).
class ChoiceChips<T> extends StatelessWidget {
  const new({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    super.key,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final v in values)
          GestureDetector(
            onTap: () => onChanged(v),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 8),

              decoration: BoxDecoration(
                color: v == selected ? AlimoColors.sage : Colors.white,
                borderRadius: BorderRadius.circular(AlimoRadius.control),
                border: Border.all(
                  color: v == selected
                      ? const Color(0xFFA0B7A4)
                      : AlimoColors.line,
                ),
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label(v),
                  style: AlimoText.label.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: v == selected ? AlimoColors.forest : AlimoColors.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class HeroPhoto extends StatelessWidget {
  const new({this.asset, this.url, this.short = false, super.key});
  final String? asset;
  final String? url;
  final bool short;

  @override
  Widget build(BuildContext context) => Container(
    height: short ? 134 : 166,
    margin: const EdgeInsets.only(bottom: 11),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AlimoColors.sage,
      borderRadius: BorderRadius.circular(AlimoRadius.hero),
    ),
    child: asset != null
        ? localImage(
            asset!,
            width: double.infinity,
            fallback: const _PhotoFallback(),
          )
        : url != null
        ? Image.network(
            url!,
            fit: BoxFit.contain,
            width: double.infinity,
            errorBuilder: (_, _, _) => const _PhotoFallback(),
          )
        : const _PhotoFallback(),
  );
}

class _PhotoFallback extends StatelessWidget {
  const new();
  @override
  Widget build(BuildContext context) => const Center(
    child: Icon(
      Icons.restaurant_outlined,
      size: 34,
      color: AlimoColors.iconSage,
    ),
  );
}

/// Carte recette : photo + légende.
class RecipeCard extends StatelessWidget {
  const new({
    required this.title,
    required this.caption,
    this.image,
    this.onTap,
    super.key,
  });
  final String title;
  final String caption;
  final String? image;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AlimoRadius.card),
      border: Border.all(color: AlimoColors.line),
    ),
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 130,
            child: image == null
                ? const ColoredBox(
                    color: AlimoColors.sage,
                    child: _PhotoFallback(),
                  )
                : localImage(
                    image!,
                    fallback: const ColoredBox(
                      color: AlimoColors.sage,
                      child: _PhotoFallback(),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AlimoText.rowTitle.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(caption, style: AlimoText.rowSub),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, size: 16),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Bloc chiffre (budget, repas déclarés).
class MeasureCard extends StatelessWidget {
  const new({
    required this.label,
    required this.value,
    this.caption,
    this.progress,
    this.footer,
    super.key,
  });
  final String label;
  final String value;
  final String? caption;
  final double? progress;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 11),
    decoration: BoxDecoration(
      color: AlimoColors.sage,
      borderRadius: BorderRadius.circular(AlimoRadius.card),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AlimoText.small.copyWith(color: const Color(0xFF305343)),
        ),
        const SizedBox(height: 4),
        Text(value, style: AlimoText.figure),
        if (progress != null)
          Container(
            height: 7,
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FBF4),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress!.clamp(0, 1),
              child: Container(
                decoration: BoxDecoration(
                  color: AlimoColors.progress,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(
            caption!,
            style: AlimoText.small.copyWith(color: const Color(0xFF305343)),
          ),
        ],
        ?footer,
      ],
    ),
  );
}

/// Feuille modale de formulaire (titre, champs, Enregistrer, Annuler).
Future<T?> showAlimoSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext context, StateSetter setState) builder,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: const Color(0x9E6E827A),
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AlimoRadius.card),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AlimoText.group.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                builder(context, setState),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Champ libellé des formulaires.
class FieldLabel extends StatelessWidget {
  const new(this.label, this.child, {super.key});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AlimoText.label),
        const SizedBox(height: 5),
        child,
      ],
    ),
  );
}
