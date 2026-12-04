import 'package:alimo_core/alimo_core.dart';

// Spec 016 · Équipements : ce que le foyer a pour cuisiner. Une recette qui
// demande un appareil absent passe après les autres et le dit ; l'IA (MCP,
// compagnon) reçoit la même liste pour proposer des plats faisables.

/// Un appareil ou ustensile de cuisine.
class Equipment {
  const new(this.id, this.label, this.hint, {this.words = const []});
  final String id;
  final String label;

  /// Pour qui hésite : à quoi il sert.
  final String hint;

  /// Mots d'une recette qui le demandent (titre, étapes, repères).
  final List<String> words;
}

/// Catalogue, du plus courant au plus rare.
const kEquipment = [
  Equipment(
    'plaques',
    'Plaques de cuisson',
    'Gaz, électrique ou induction',
    words: [
      'poêle',
      'casserole',
      'fais revenir',
      'fais cuire',
      'faire cuire',
      'mijoter',
      'fais dorer',
      'fais frire',
      'bouillir',
      'cuis',
      'cuire',
      'chauffe',
    ],
  ),
  Equipment(
    'four',
    'Four',
    'Gratins, rôtis, tartes, gâteaux',
    words: ['four', 'enfourne', 'gratin', 'papillote'],
  ),
  Equipment(
    'micro-ondes',
    'Micro-ondes',
    'Réchauffer, décongeler',
    words: ['micro-ondes'],
  ),
  Equipment(
    'mixeur',
    'Mixeur ou blender',
    'Soupes, sauces, smoothies',
    words: ['mixe', 'mixeur', 'blender'],
  ),
  Equipment(
    'batteur',
    'Batteur ou robot',
    'Pâtes, crèmes, blancs en neige',
    words: ['batteur', 'robot', 'blancs en neige'],
  ),
  Equipment(
    'autocuiseur',
    'Autocuiseur',
    'Légumineuses et viandes plus vite',
    words: ['autocuiseur', 'cocotte-minute'],
  ),
  Equipment(
    'vapeur',
    'Cuit-vapeur',
    'Légumes, poisson, attiéké',
    words: ['cuit-vapeur', 'couscoussier'],
  ),
  Equipment(
    'grill',
    'Grill ou barbecue',
    'Poissons et viandes grillés',
    words: ['barbecue', 'grill'],
  ),
  Equipment(
    'friteuse',
    'Friteuse',
    'Frites, beignets (une casserole suffit)',
    words: ['friteuse'],
  ),
  Equipment('wok', 'Wok', 'Sautés rapides', words: ['wok']),
];

Equipment? equipmentById(String id) =>
    kEquipment.where((e) => e.id == id).firstOrNull;

/// Ce qu'une recette demande : ce qu'elle déclare (les recettes d'Alimo),
/// sinon ce que ses mots disent (« enfourne », « mixe »…), mot entier ou
/// presque (« fourchette » ne demande pas de four).
Set<String> equipmentFor(Recipe r) {
  if (r.equipment.isNotEmpty) return r.equipment.toSet();
  final text = [
    r.title,
    for (final s in r.steps) s.text,
  ].join(' ').toLowerCase();
  bool has(String w) =>
      RegExp('(?<![a-zà-ÿœ])${RegExp.escape(w)}[a-zà-ÿœ]{0,2}(?![a-zà-ÿœ])')
          .hasMatch(text);
  return {
    for (final e in kEquipment)
      if (e.words.any(has)) e.id,
  };
}

/// Ce qui manque au foyer pour [r]. Vide si le foyer n'a rien déclaré :
/// on ne suppose pas qu'il n'a rien.
Set<String> missingEquipment(Recipe r, Set<String> owned) =>
    owned.isEmpty ? const {} : equipmentFor(r).difference(owned);

/// « Il faut un four », « Il faut un four et un mixeur ».
String missingCaption(Set<String> missing) {
  String a(String id) => switch (id) {
    'plaques' => 'des plaques de cuisson',
    'friteuse' => 'une friteuse',
    _ => 'un ${(equipmentById(id)?.label ?? id).toLowerCase()}',
  };
  final parts = [for (final id in missing) a(id)];
  if (parts.isEmpty) return '';
  return 'Il faut ${parts.length == 1 ? parts.first : '${parts.sublist(0, parts.length - 1).join(', ')} et ${parts.last}'}';
}
