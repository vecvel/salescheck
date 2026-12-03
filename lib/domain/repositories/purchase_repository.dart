import '../entities/purchase.dart';

abstract class PurchaseRepository {
  /// Stores the purchase and its items in one transaction. Each item linked
  /// to a stock-tracked product adds its quantity to stock; with
  /// [updateCostPrice] every linked product's costPrice becomes the item's
  /// unitCost (when > 0). total = Σ item lineTotal when there are items.
  /// Returns the new id.
  Future<int> addPurchase(Purchase purchase, {bool updateCostPrice = true});

  /// Newest first, with items. Days inclusive (see CustomerRepository).
  Future<List<Purchase>> getPurchases({DateTime? from, DateTime? to});

  Future<Purchase?> getPurchase(int id);

  /// Takes the stock back out (stock-tracked products) and deletes it.
  /// Cost prices are not reverted.
  Future<void> deletePurchase(int id);
}
