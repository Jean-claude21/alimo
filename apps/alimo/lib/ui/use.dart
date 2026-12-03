import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Spec 010 · « J'ai utilisé… » : dire ou écrire ce qu'on a mangé, fini, jeté
// ou donné ; Alimo retrouve les lots et montre ce qu'il va faire avant.

/// Une ligne comprise et le lot qu'elle touche.
class _Plan {
  const new(this.line, this.lot, this.amount);
  final UseLine line;
  final Lot? lot;

  /// Quantité retirée (null = tout le lot).
  final double? amount;
}

class UseView extends StatefulWidget {
  const new({super.key});

  @override
  State<UseView> createState() => _UseViewState();
}

class _UseViewState extends State<UseView> {
  final _text = TextEditingController();
  final _speech = SpeechToText();
  bool _listening = false;
  String? _message;

  @override
  void dispose() {
    unawaited(_speech.cancel());
    _text.dispose();
    super.dispose();
  }

  Future<void> _dictate() async {
    if (_listening) {
      await _speech.stop();
      return;
    }
    final ok = await _speech.initialize(
      onStatus: (s) {
        if (mounted && (s == 'done' || s == 'notListening')) {
          setState(() => _listening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(
        () => _message = 'La dictée n’est pas disponible ici. Utilise le micro de ton clavier.',
      );
      return;
    }
    setState(() {
      _listening = true;
      _message = null;
    });
    await _speech.listen(
      onResult: (r) {
        if (mounted) setState(() => _text.text = r.recognizedWords);
      },
      listenOptions: SpeechListenOptions(
        localeId: 'fr_FR',
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      ),
    );
  }

  List<_Plan> _plans(List<Lot> lots, DateTime now) => [
    for (final line in parseUse(_text.text))
      () {
        // Le lot du même aliment qui doit partir le premier.
        final matches = lots.where((l) => sameFood(l.name, line.name)).toList()
          ..sort((a, b) {
            final ea = effectiveExpiry(a);
            final eb = effectiveExpiry(b);
            if (ea == null || eb == null) return ea == null ? 1 : -1;
            return ea.compareTo(eb);
          });
        final lot = matches.firstOrNull;
        final amount = switch (line.kind) {
          UseKind.used when line.quantity != null => line.quantity,
          // « mangé la pomme » : une unité si le lot se compte, sinon tout.
          UseKind.used when lot != null && _countable(lot.unit) => 1.0,
          _ => null,
        };
        return _Plan(line, lot, amount);
      }(),
  ];

  static bool _countable(String unit) =>
      !{'g', 'kg', 'mL', 'L', 'cL'}.contains(unit);

  String _what(_Plan p) {
    final l = p.lot!;
    final all = p.amount == null || p.amount! >= l.quantity;
    return switch (p.line.kind) {
      UseKind.thrown => 'Jeté · sort de ta cuisine',
      UseKind.given => 'Donné · sort de ta cuisine',
      _ when all => 'Fini · sort de ta cuisine',
      _ =>
        '${fmtQty(p.amount!, l.unit)} en moins · il en restera ${fmtQty(l.quantity - p.amount!, l.unit)}',
    };
  }

  Future<void> _apply(List<_Plan> plans) async {
    final action = AppScope.of(context).action;
    Ops.instance.count('use.spoken');
    var n = 0;
    for (final p in plans) {
      final l = p.lot;
      if (l == null) continue;
      n++;
      switch (p.line.kind) {
        case UseKind.thrown:
          await action.logLotEvent(l.id, LotEventType.perte, action.now);
        case UseKind.given:
          await action.logLotEvent(l.id, LotEventType.don, action.now);
        case UseKind.used || UseKind.finished:
          if (p.amount == null) {
            await action.logLotEvent(
              l.id,
              LotEventType.consommation,
              action.now,
            );
          } else {
            await action.useSome(l.id, p.amount!);
          }
      }
    }
    if (!mounted) return;
    toast(context, '$n geste${n > 1 ? 's' : ''} enregistré${n > 1 ? 's' : ''}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final plans = _plans(scope.state.lots, scope.now);
    final found = plans.where((p) => p.lot != null).toList();
    return AlimoScreen(
      header: 'Cuisine',
      title: 'J’ai utilisé…',
      subtitle: 'Dis-le comme tu le dirais : « j’ai fini le lait, mangé deux yaourts et jeté la salade ».',
      actions: [
        PrimaryButton(
          found.isEmpty
              ? 'Enregistrer'
              : 'Enregistrer ${found.length} geste${found.length > 1 ? 's' : ''}',
          onPressed: found.isEmpty ? null : () => _apply(plans),
        ),
      ],
      children: [
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'J’ai mangé deux yaourts et fini le lait',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        OutlineAction(
          _listening ? 'J’écoute… touche pour arrêter' : 'Dicter',
          icon: _listening ? Icons.stop : Icons.mic_none,
          onPressed: _dictate,
        ),
        if (_message != null) Note(_message!, warm: true),
        if (plans.isNotEmpty) ...[
          const GroupTitle('Ce que je vais faire'),
          RowList(
            children: [
              for (final p in plans)
                if (p.lot case final l?)
                  AlimoRow(
                    leading: FoodThumb.lot(l),
                    title: l.name,
                    subtitle: _what(p),
                  )
                else
                  AlimoRow(
                    tone: RowTone.alert,
                    leading: FoodThumb(p.line.name),
                    title: p.line.name,
                    subtitle: 'Pas trouvé dans ta cuisine : rien ne change',
                  ),
            ],
          ),
        ],
      ],
    );
  }
}
