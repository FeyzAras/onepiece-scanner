import 'package:onepiece_scanner/my_decks.dart';

/// Ein eigenes Deck aus einer Vorlage, ohne den Umweg ueber [MeineDecks].
MeinDeck probeDeck(
  ({String? leaderId, String? partnerId, Map<String, int> karten}) vorlage,
  String format,
) =>
    MeinDeck(
      id: 'probe',
      name: 'Probe',
      leaderId: vorlage.leaderId,
      partnerId: vorlage.partnerId,
      format: format,
      karten: vorlage.karten,
      geaendert: DateTime(2026),
    );
