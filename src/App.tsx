import React, { useState, useEffect } from 'react';
import { Check } from 'lucide-react';
import { Header } from './components/Header';
import { Hero } from './components/Hero';
import { ServicesSection } from './components/ServicesSection';
import { ProductsSection } from './components/ProductsSection';
import { SeedCalculator } from './components/SeedCalculator';
import { AboutSection } from './components/AboutSection';
import { ContactSection } from './components/ContactSection';
import { Footer } from './components/Footer';
import { QuoteModal } from './components/QuoteModal';
import { FloatingWhatsApp } from './components/FloatingWhatsApp';
import { AdminCatalogModal } from './components/AdminCatalogModal';
import { ProductFormModal } from './components/ProductFormModal';
import { AdminAuthModal } from './components/AdminAuthModal';
import { FeaturedInfoSection } from './components/FeaturedInfoSection';
import { FeaturedInfoModal } from './components/FeaturedInfoModal';
import { OfflineIndicator } from './components/OfflineIndicator';
import { AgroCalendarSection } from './components/AgroCalendarSection';
import { CartDrawerModal } from './components/CartDrawerModal';
import { useProductsCatalog } from './hooks/useProductsCatalog';
import { useAdminAuth } from './hooks/useAdminAuth';
import { useFeaturedInfo } from './hooks/useFeaturedInfo';
import { useBrandConfig } from './hooks/useBrandConfig';
import { useCart } from './hooks/useCart';
import { isSupabaseConfigured } from './lib/supabase';
import { ProductItem, FeaturedInfoItem } from './types';

export default function App() {
  const [isQuoteOpen, setIsQuoteOpen] = useState<boolean>(false);
  const [quoteInitialProduct, setQuoteInitialProduct] = useState<string>('');

  // CRUD Catalog State & Hook
  const {
    products,
    isLoaded: isProductsLoaded,
    hasCloudLoaded,
    isCloudInitialized,
    syncAllToCloud,
    addProduct,
    updateProduct,
    deleteProduct,
    deleteAllProducts,
    deleteMultipleProducts,
    duplicateProduct,
    resetToDefault,
    importCatalog,
    exportCatalogJSON,
  } = useProductsCatalog();

  // Featured Info (Comunicados & Destaques) Hook
  const {
    featuredItems,
    hasCloudLoaded: hasFeaturedCloudLoaded,
    isCloudInitialized: isFeaturedCloudInitialized,
    syncFeaturedToCloud,
    addFeaturedItem,
    updateFeaturedItem,
    toggleActive: toggleFeaturedInfoActive,
    deleteFeaturedItem,
  } = useFeaturedInfo();

  // Brand Config Hook (for cloud sync of custom logo)
  const { syncLogoToCloud } = useBrandConfig();

  // Admin PIN Auth Hook
  const {
    isAuthenticated,
    isAuthModalOpen,
    authActionTitle,
    checkOrPromptAuth,
    handleAuthSuccess,
    handleCloseAuth,
    lockAdminSession,
    changeAdminPin,
  } = useAdminAuth();

  // Persistent Order Cart ("Minha Lista de Pedido") Hook
  const {
    items: cartItems,
    totalItems: cartTotalItems,
    estimatedTotalMzn,
    hasUnpricedItems,
    addToCart,
    updateQuantity: updateCartQuantity,
    removeFromCart: removeCartItem,
    clearCart,
  } = useCart();

  const [isCartOpen, setIsCartOpen] = useState<boolean>(false);
  const [mapsQuotaExceeded, setMapsQuotaExceeded] = useState<boolean>(false);

  const [isAdminCatalogOpen, setIsAdminCatalogOpen] = useState<boolean>(false);
  const [isProductFormOpen, setIsProductFormOpen] = useState<boolean>(false);
  const [editingProduct, setEditingProduct] = useState<ProductItem | null>(null);

  // Featured Info Modal State
  const [isFeaturedInfoModalOpen, setIsFeaturedInfoModalOpen] = useState<boolean>(false);
  const [editingFeaturedInfo, setEditingFeaturedInfo] = useState<FeaturedInfoItem | null>(null);

  const [toastMessage, setToastMessage] = useState<string | null>(null);

  const showToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => {
      setToastMessage(null);
    }, 4500);
  };

  useEffect(() => {
    const handleBrandUpdated = (e: Event) => {
      const customEvent = e as CustomEvent<{ logo?: string | null }>;
      if (customEvent.detail && customEvent.detail.logo) {
        showToast('Logótipo da empresa atualizado e guardado com sucesso!');
      } else {
        showToast('Emblema oficial restaurado e guardado com sucesso!');
      }
    };
    window.addEventListener('raffa_brand_updated', handleBrandUpdated);

    const handleMapsQuotaExceeded = () => {
      setMapsQuotaExceeded(true);
    };
    window.addEventListener('gmp-quota-exceeded', handleMapsQuotaExceeded);

    return () => {
      window.removeEventListener('raffa_brand_updated', handleBrandUpdated);
      window.removeEventListener('gmp-quota-exceeded', handleMapsQuotaExceeded);
    };
  }, []);

  const autoSeededCatalogRef = React.useRef(false);
  const autoSeededFeaturedRef = React.useRef(false);

  // Automatically seed initial catalog, featured info & logo to Supabase once admin unlocks with PIN
  useEffect(() => {
    if (!isSupabaseConfigured || !isAuthenticated) {
      return;
    }

    if (hasCloudLoaded && !isCloudInitialized && !autoSeededCatalogRef.current) {
      autoSeededCatalogRef.current = true;
      void syncAllToCloud().then((res) => {
        if (res.cloudError) {
          console.warn('Sincronização automática em segundo plano (catálogo):', res.cloudError);
          autoSeededCatalogRef.current = false;
        }
      });
    }

    if (hasFeaturedCloudLoaded && !isFeaturedCloudInitialized && !autoSeededFeaturedRef.current) {
      autoSeededFeaturedRef.current = true;
      void syncFeaturedToCloud().catch((err) => {
        console.warn('Sincronização automática em segundo plano (destaques):', err);
        autoSeededFeaturedRef.current = false;
      });
      void syncLogoToCloud().catch((err) => {
        console.warn('Sincronização automática em segundo plano (logótipo):', err);
      });
    }
  }, [
    isAuthenticated,
    hasCloudLoaded,
    isCloudInitialized,
    hasFeaturedCloudLoaded,
    isFeaturedCloudInitialized,
    syncAllToCloud,
    syncFeaturedToCloud,
    syncLogoToCloud,
  ]);

  // Close & Lock Admin Panel (Ensures PIN is strictly requested on every return)
  const handleCloseAdminCatalog = () => {
    setIsAdminCatalogOpen(false);
    lockAdminSession();
  };

  const handleCloseProductForm = () => {
    setIsProductFormOpen(false);
    setEditingProduct(null);
    if (!isAdminCatalogOpen) {
      lockAdminSession();
    }
  };

  const handleOpenQuote = (productName?: string) => {
    if (productName) {
      setQuoteInitialProduct(productName);
    } else {
      setQuoteInitialProduct('');
    }
    setIsQuoteOpen(true);
  };

  const handleCloseQuote = () => {
    setIsQuoteOpen(false);
    setQuoteInitialProduct('');
  };

  // Protected Admin CRUD Actions (requires PIN 4029)
  const handleOpenAdminCatalogProtected = () => {
    checkOrPromptAuth('Gerir Catálogo', () => {
      setIsAdminCatalogOpen(true);
    });
  };

  const handleAddNewProductProtected = () => {
    checkOrPromptAuth('Cadastrar Novo Produto', () => {
      setEditingProduct(null);
      setIsProductFormOpen(true);
    });
  };

  const handleEditProductProtected = (product: ProductItem) => {
    checkOrPromptAuth(`Editar Produto "${product.name}"`, () => {
      setEditingProduct(product);
      setIsProductFormOpen(true);
    });
  };

  const executeDeleteProduct = async (id: string) => {
    const target = products.find((p) => p.id === id);
    const res = await deleteProduct(id);
    if (res.cloudError) {
      showToast(`Erro ao eliminar "${target?.name || ''}" no Supabase: ${res.cloudError}`);
    } else {
      showToast(`Produto "${target?.name || ''}" eliminado do Supabase e da cache.`);
    }
    return res;
  };

  const handleDeleteProductProtected = async (id: string) => {
    if (!isAuthenticated) {
      checkOrPromptAuth('Eliminar Produto na Totalidade', () => {
        void executeDeleteProduct(id);
      });
      return { syncedToCloud: false, cloudError: 'Autenticação necessária.' };
    }
    return executeDeleteProduct(id);
  };

  const executeDeleteAllProducts = async () => {
    const res = await deleteAllProducts();
    if (res.cloudError) {
      showToast(`Erro ao limpar catálogo no Supabase: ${res.cloudError}`);
    } else {
      showToast('Todos os produtos foram eliminados do Supabase e da cache.');
    }
    return res;
  };

  const handleDeleteAllProductsProtected = async () => {
    if (!isAuthenticated) {
      checkOrPromptAuth('Eliminar Todos os Produtos na Totalidade', () => {
        void executeDeleteAllProducts();
      });
      return { syncedToCloud: false, cloudError: 'Autenticação necessária.' };
    }
    return executeDeleteAllProducts();
  };

  const executeDeleteMultipleProducts = async (ids: string[]) => {
    const res = await deleteMultipleProducts(ids);
    if (res.cloudError) {
      showToast(`Erro ao eliminar no Supabase: ${res.cloudError}`);
    } else {
      showToast(`${ids.length} produto(s) eliminado(s) do Supabase e da cache.`);
    }
    return res;
  };

  const handleDeleteMultipleProductsProtected = async (ids: string[]) => {
    if (!isAuthenticated) {
      checkOrPromptAuth(`Eliminar ${ids.length} Produtos na Totalidade`, () => {
        void executeDeleteMultipleProducts(ids);
      });
      return { syncedToCloud: false, cloudError: 'Autenticação necessária.' };
    }
    return executeDeleteMultipleProducts(ids);
  };

  const handleSaveProduct = async (productData: Omit<ProductItem, 'id'> & { id?: string }) => {
    if (productData.id) {
      const res = await updateProduct(productData.id, productData);
      if (res.cloudError) {
        showToast(`"${productData.name}" guardado localmente. Supabase: ${res.cloudError}`);
      } else if (res.syncedToCloud) {
        showToast(`"${productData.name}" atualizado e sincronizado com o Supabase!`);
      } else {
        showToast(`"${productData.name}" atualizado e guardado localmente.`);
      }
    } else {
      const res = await addProduct(productData);
      if (res.cloudError) {
        showToast(`"${productData.name}" guardado localmente. Supabase: ${res.cloudError}`);
      } else if (res.syncedToCloud) {
        showToast(`Novo produto "${productData.name}" gravado no Supabase com sucesso!`);
      } else {
        showToast(`Novo produto "${productData.name}" adicionado e guardado localmente.`);
      }
    }
    setIsProductFormOpen(false);
    setEditingProduct(null);
    if (!isAdminCatalogOpen) {
      lockAdminSession();
    }
  };

  // Handlers for Featured Info (Comunicados & Informações em Destaque)
  const handleAddNewFeaturedInfoProtected = () => {
    checkOrPromptAuth('Adicionar Informação ao Destaque', () => {
      setEditingFeaturedInfo(null);
      setIsFeaturedInfoModalOpen(true);
    });
  };

  const handleEditFeaturedInfoProtected = (item: FeaturedInfoItem) => {
    checkOrPromptAuth(`Editar Informação "${item.title}"`, () => {
      setEditingFeaturedInfo(item);
      setIsFeaturedInfoModalOpen(true);
    });
  };

  const handleToggleFeaturedInfoActiveProtected = (id: string) => {
    checkOrPromptAuth('Alterar Exibição no Destaque', async () => {
      const res = await toggleFeaturedInfoActive(id);
      if (res.cloudError) {
        showToast(`Visibilidade alterada localmente. Supabase: ${res.cloudError}`);
      } else {
        showToast('Estado de exibição no destaque atualizado com sucesso!');
      }
    });
  };

  const handleDeleteFeaturedInfoProtected = (id: string) => {
    checkOrPromptAuth('Eliminar Informação do Destaque', async () => {
      const res = await deleteFeaturedItem(id);
      if (res.cloudError) {
        showToast(`Informação eliminada localmente. Supabase: ${res.cloudError}`);
      } else {
        showToast('Informação eliminada com sucesso!');
      }
    });
  };

  const handleSaveFeaturedInfo = async (infoData: Omit<FeaturedInfoItem, 'id' | 'createdAt'> & { id?: string }) => {
    if (infoData.id) {
      const res = await updateFeaturedItem(infoData.id, infoData);
      if (res.cloudError) {
        showToast(`"${infoData.title}" guardado localmente. Supabase: ${res.cloudError}`);
      } else {
        showToast(`Informação "${infoData.title}" atualizada com sucesso!`);
      }
    } else {
      const res = await addFeaturedItem(infoData);
      if (res.cloudError) {
        showToast(`"${infoData.title}" guardado localmente. Supabase: ${res.cloudError}`);
      } else {
        showToast(`Nova informação "${infoData.title}" publicada no destaque com sucesso!`);
      }
    }
    setIsFeaturedInfoModalOpen(false);
    setEditingFeaturedInfo(null);
    if (!isAdminCatalogOpen) {
      lockAdminSession();
    }
  };

  const handleAddToCart = (product: ProductItem) => {
    addToCart(product, 1);
    showToast(`"${product.name}" adicionado à sua lista de pedido!`);
  };

  return (
    <div className="min-h-screen flex flex-col bg-stone-50 text-stone-900 font-['Plus_Jakarta_Sans',sans-serif]">
      {/* Google Maps Case A Quota Warning Banner */}
      {mapsQuotaExceeded && (
        <div className="bg-amber-50 border-b border-amber-200 text-amber-900 px-4 py-2.5 text-xs md:text-sm text-center sticky top-0 z-50 shadow-sm">
          <span>
            Google Maps Platform quota reached. If you are the app owner, visit{' '}
            <a
              href="https://developers.google.com/maps/ai/ai-studio?utm_campaign=gmp_mcp_codeassist_v1_aistudio#quota_exceeded_errors"
              target="_blank"
              rel="noopener noreferrer"
              className="underline font-semibold text-amber-950 hover:text-amber-800"
            >
              maps developer site
            </a>{' '}
            for instructions to update your account.
          </span>
        </div>
      )}

      {/* Navigation Header */}
      <Header 
        onOpenQuote={handleOpenQuote}
        onOpenAdminCatalog={handleOpenAdminCatalogProtected}
        onAddNewProduct={handleAddNewProductProtected}
        onOpenCart={() => setIsCartOpen(true)}
        cartItemCount={cartTotalItems}
      />

      {/* Main Content Sections */}
      <main className="flex-1">
        {/* 1. Hero Section matching prompt */}
        <Hero onOpenQuote={() => handleOpenQuote('Pacote de Início de Campanha')} />

        {/* Informações & Comunicados em Destaque Section */}
        <FeaturedInfoSection 
          items={featuredItems}
          onOpenQuote={handleOpenQuote}
        />

        {/* 2. Services Section (Sementes, Fertilizantes, Agroquímicos, Equipamentos, Prestação de Serviços) */}
        <ServicesSection onOpenQuote={handleOpenQuote} />

        {/* 3. Products Section ("Nossas Sementes" with interactive CRUD integration & categories) */}
        <ProductsSection 
          products={products}
          isLoading={!isProductsLoaded}
          onOpenQuote={handleOpenQuote}
          onOpenAdminCatalog={handleOpenAdminCatalogProtected}
          onAddNewProduct={handleAddNewProductProtected}
          onEditProduct={handleEditProductProtected}
          onAddToCart={handleAddToCart}
        />

        {/* 4. Agronomic Calculator for Seed & Fertilizer Requirements */}
        <SeedCalculator onOpenQuote={handleOpenQuote} />

        {/* 5. Regional Agricultural Calendar (Ribaué & Nampula) */}
        <AgroCalendarSection onOpenQuote={handleOpenQuote} />

        {/* 6. Quem Somos Section (About Raffa Aliados do Campo in Namiconha, Ribaué) */}
        <AboutSection onOpenQuote={() => handleOpenQuote('Parceria Geral / Associação')} />

        {/* 7. Contact Section (WhatsApp 870095149, Tel 848361130, Email raffaaliadosdocampo@gmail.com, Namiconha - Ribaué) */}
        <ContactSection onOpenQuote={() => handleOpenQuote()} />
      </main>

      {/* Footer */}
      <Footer 
        onOpenAdminCatalog={handleOpenAdminCatalogProtected}
      />

      {/* Floating Action Button */}
      <FloatingWhatsApp />

      {/* Offline Connectivity Banner */}
      <OfflineIndicator />

      {/* Interactive Quotation Modal */}
      <QuoteModal
        isOpen={isQuoteOpen}
        onClose={handleCloseQuote}
        initialProduct={quoteInitialProduct}
      />

      {/* Persistent Order Cart Drawer */}
      <CartDrawerModal
        isOpen={isCartOpen}
        onClose={() => setIsCartOpen(false)}
        items={cartItems}
        estimatedTotalMzn={estimatedTotalMzn}
        hasUnpricedItems={hasUnpricedItems}
        onUpdateQuantity={updateCartQuantity}
        onRemoveItem={removeCartItem}
        onClearCart={clearCart}
      />

      {/* CRUD Admin Management Center Modal */}
      <AdminCatalogModal
        isOpen={isAdminCatalogOpen}
        onClose={handleCloseAdminCatalog}
        products={products}
        onAddNew={handleAddNewProductProtected}
        onEdit={(product) => {
          handleEditProductProtected(product);
        }}
        onDelete={handleDeleteProductProtected}
        onDeleteAll={handleDeleteAllProductsProtected}
        onDeleteMultiple={handleDeleteMultipleProductsProtected}
        onDuplicate={duplicateProduct}
        onResetToDefault={resetToDefault}
        onImportJSON={importCatalog}
        onExportJSON={exportCatalogJSON}
        featuredItems={featuredItems}
        onAddNewFeaturedInfo={handleAddNewFeaturedInfoProtected}
        onEditFeaturedInfo={handleEditFeaturedInfoProtected}
        onToggleFeaturedInfoActive={handleToggleFeaturedInfoActiveProtected}
        onDeleteFeaturedInfo={handleDeleteFeaturedInfoProtected}
        onChangeAdminPin={changeAdminPin}
      />

      {/* CRUD Create/Edit Product Modal */}
      <ProductFormModal
        isOpen={isProductFormOpen}
        onClose={handleCloseProductForm}
        onSave={handleSaveProduct}
        initialProduct={editingProduct}
      />

      {/* CRUD Create/Edit Featured Information Modal */}
      <FeaturedInfoModal
        isOpen={isFeaturedInfoModalOpen}
        onClose={() => {
          setIsFeaturedInfoModalOpen(false);
          setEditingFeaturedInfo(null);
        }}
        onSave={handleSaveFeaturedInfo}
        initialInfo={editingFeaturedInfo}
      />

      {/* Security PIN 4029 Authentication Modal */}
      <AdminAuthModal
        isOpen={isAuthModalOpen}
        onClose={handleCloseAuth}
        onSuccess={handleAuthSuccess}
        actionTitle={authActionTitle}
      />

      {/* Floating Save Confirmation Notification */}
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-[200] max-w-md bg-stone-900 text-white px-5 py-3.5 rounded-2xl shadow-2xl border border-stone-700 flex items-center gap-3 animate-in fade-in slide-in-from-bottom-4">
          <div className="w-7 h-7 rounded-xl bg-emerald-600 flex items-center justify-center text-white shrink-0 shadow-sm">
            <Check className="w-4 h-4" />
          </div>
          <div className="text-xs font-semibold leading-snug">
            {toastMessage}
          </div>
        </div>
      )}
    </div>
  );
}
