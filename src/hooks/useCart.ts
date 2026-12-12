import { useState, useCallback } from 'react';
import { CartItem, ProductItem } from '../types';

export function useCart() {
  const [items, setItems] = useState<CartItem[]>([]);

  const addToCart = useCallback((product: ProductItem, quantityToAdd = 1) => {
    setItems((prev) => {
      const existingIndex = prev.findIndex((i) => i.productId === product.id);
      if (existingIndex >= 0) {
        return prev.map((item, idx) =>
          idx === existingIndex
            ? { ...item, quantity: item.quantity + quantityToAdd }
            : item
        );
      }
      return [
        ...prev,
        {
          productId: product.id,
          name: product.name,
          categoryLabel: product.categoryLabel,
          priceMzn: product.priceMzn,
          priceUnit: product.priceUnit || 'unidade',
          quantity: quantityToAdd,
          image: product.image,
        },
      ];
    });
  }, []);

  const updateQuantity = useCallback((productId: string, quantity: number) => {
    setItems((prev) =>
      quantity <= 0
        ? prev.filter((item) => item.productId !== productId)
        : prev.map((item) =>
            item.productId === productId ? { ...item, quantity } : item
          )
    );
  }, []);

  const removeFromCart = useCallback((productId: string) => {
    setItems((prev) => prev.filter((item) => item.productId !== productId));
  }, []);

  const clearCart = useCallback(() => {
    setItems([]);
  }, []);

  const totalItems = items.reduce((sum, item) => sum + item.quantity, 0);
  const estimatedTotalMzn = items.reduce(
    (sum, item) => sum + (item.priceMzn && item.priceMzn > 0 ? item.priceMzn * item.quantity : 0),
    0
  );
  const hasUnpricedItems = items.some((item) => !item.priceMzn || item.priceMzn <= 0);

  return {
    items,
    totalItems,
    estimatedTotalMzn,
    hasUnpricedItems,
    addToCart,
    updateQuantity,
    removeFromCart,
    clearCart,
  };
}
