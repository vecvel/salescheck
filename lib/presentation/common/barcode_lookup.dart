import '../../domain/entities/product_entity.dart';

/// What a scanned code resolved to: a catalogue product or nothing.
sealed class BarcodeLookup {
  const BarcodeLookup();
}

/// The scanned code belongs to [product].
final class BarcodeMatch extends BarcodeLookup {
  final ProductEntity product;
  const BarcodeMatch(this.product);
}

/// No product carries [code] (already trimmed).
final class BarcodeMiss extends BarcodeLookup {
  final String code;
  const BarcodeMiss(this.code);
}

/// The trimmed code, or `null` when [raw] is null or blank.
String? cleanBarcode(String? raw) {
  final code = raw?.trim();
  return (code == null || code.isEmpty) ? null : code;
}

/// The non-archived product in [products] whose barcode equals [code]
/// (both trimmed, exact match), else `null`. Mirrors
/// `ProductRepository.findByBarcode` for lists already in memory.
ProductEntity? productWithBarcode(
  Iterable<ProductEntity> products,
  String code,
) {
  final wanted = code.trim();
  if (wanted.isEmpty) return null;
  for (final p in products) {
    if (!p.isArchived && p.barcode?.trim() == wanted) return p;
  }
  return null;
}

/// Resolves a scan result: `null` when the scan was cancelled (or empty),
/// otherwise a [BarcodeMatch] or [BarcodeMiss] using [find] for the lookup.
Future<BarcodeLookup?> lookupScannedBarcode(
  String? raw,
  Future<ProductEntity?> Function(String code) find,
) async {
  final code = cleanBarcode(raw);
  if (code == null) return null;
  final product = await find(code);
  return product == null ? BarcodeMiss(code) : BarcodeMatch(product);
}

/// Accepts a code only once the camera has read the same value on
/// [confirmations] consecutive detections, which filters out the odd
/// misread of a 1D barcode. Blank values are ignored and do not break a run.
class BarcodeReadFilter {
  final int confirmations;
  String? _last;
  int _count = 0;

  BarcodeReadFilter({this.confirmations = 2}) : assert(confirmations >= 1);

  /// Feeds one detection (the raw values in that frame); returns the code
  /// to accept, or `null` to keep scanning.
  String? add(Iterable<String?> rawValues) {
    String? code;
    for (final raw in rawValues) {
      code = cleanBarcode(raw);
      if (code != null) break;
    }
    if (code == null) return null;
    if (code == _last) {
      _count++;
    } else {
      _last = code;
      _count = 1;
    }
    return _count >= confirmations ? code : null;
  }

  void reset() {
    _last = null;
    _count = 0;
  }
}
