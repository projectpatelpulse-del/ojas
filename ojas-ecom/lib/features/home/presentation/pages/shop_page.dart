import 'package:ojas_user/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ojas_user/core/widgets/ojas_layout.dart';
import 'package:ojas_user/core/widgets/centered_content.dart';
import 'package:ojas_user/core/utils/responsive.dart';
import 'package:ojas_user/core/controllers/home_controller.dart';
import 'package:ojas_user/features/cart/application/cart_controller.dart';
import 'package:ojas_user/core/controllers/wishlist_controller.dart';
import 'package:ojas_user/features/home/domain/models/product_model.dart';
import 'package:ojas_user/features/home/presentation/widgets/cart_drawer.dart';
import 'package:ojas_user/core/utils/url_helper.dart';
import 'package:ojas_user/core/routes/app_router.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../../core/services/session_service.dart';
import '../../../../core/services/seo_helper.dart';

class ShopPage extends StatefulWidget {
  final String? initialCategory;
  final String? initialSubCategory;
  final String? initialSearch;

  const ShopPage({
    super.key,
    this.initialCategory,
    this.initialSubCategory,
    this.initialSearch,
  });

  @override
  State<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends State<ShopPage> {
  String _selectedCategory = 'All';
  String _selectedSubCategory = 'All';
  String _selectedBrand = 'All';
  String _selectedPrice = 'All';
  bool _inStockOnly = false;
  String _sortBy = 'Featured';
  String _searchQuery = '';
  final TextEditingController _searchTextController = TextEditingController();

  int _currentPage = 1;
  int _pageSize = 20;
  bool _hasResolvedCategories = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != null) {
      _selectedCategory = widget.initialCategory!;
      _resolveInitialCategory();
    }
    if (widget.initialSubCategory != null) {
      _selectedSubCategory = widget.initialSubCategory!;
      _resolveInitialSubCategory();
    }
    if (widget.initialSearch != null) {
      _searchQuery = widget.initialSearch!;
      _searchTextController.text = _searchQuery;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateBrowserUrl(pushState: false);
    });
  }

  @override
  void didUpdateWidget(covariant ShopPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != oldWidget.initialCategory ||
        widget.initialSubCategory != oldWidget.initialSubCategory ||
        widget.initialSearch != oldWidget.initialSearch) {
      if (widget.initialCategory != null) {
        _selectedCategory = widget.initialCategory!;
        _resolveInitialCategory();
      } else {
        _selectedCategory = 'All';
      }
      if (widget.initialSubCategory != null) {
        _selectedSubCategory = widget.initialSubCategory!;
        _resolveInitialSubCategory();
      } else {
        _selectedSubCategory = 'All';
      }
      if (widget.initialSearch != null) {
        _searchQuery = widget.initialSearch!;
        _searchTextController.text = _searchQuery;
      } else {
        _searchQuery = '';
        _searchTextController.clear();
      }
      _currentPage = 1;
      _updateBrowserUrl(pushState: false);
    }
  }

  void _syncInitialFilters() {
    if (_hasResolvedCategories) return;
    if (HomeController.instance.categories.isNotEmpty) {
      if (widget.initialCategory != null && widget.initialCategory != 'All') {
        _resolveInitialCategory();
      }
      if (widget.initialSubCategory != null && widget.initialSubCategory != 'All') {
        _resolveInitialSubCategory();
      }
      _hasResolvedCategories = true;
    }
  }

  void _updateBrowserUrl({bool pushState = false}) {
    if (!kIsWeb) return;
    final url = UrlHelper.categoryUrl(_selectedCategory, _selectedSubCategory);
    String fullUrl = url;
    if (_searchQuery.isNotEmpty) {
      fullUrl += '${url.contains('?') ? '&' : '?'}search=${Uri.encodeComponent(_searchQuery)}';
    }
    UrlHelper.updateBrowserUrl(fullUrl, pushState: pushState);

    // Technical SEO: Manage Canonical, Robots Directive, and H1
    final bool hasParameterFilters = _searchQuery.isNotEmpty || 
        _selectedPrice != 'All' || 
        _selectedBrand != 'All' || 
        _inStockOnly || 
        _sortBy != 'Featured' || 
        _currentPage > 1;

    if (hasParameterFilters) {
      // Filter combinations and searches get noindex, follow with canonical pointing to base category/shop
      SeoHelper.setRobotsDirective(noIndex: true);
      SeoHelper.setCanonical(url);
    } else {
      // Clean indexable category/subcategory pages
      SeoHelper.setRobotsDirective(noIndex: false);
      SeoHelper.setCanonical(url);
    }

    String heading = 'All Products';
    if (_selectedCategory != 'All') {
      heading = _selectedCategory;
      if (_selectedSubCategory != 'All') {
        heading = '$_selectedSubCategory - $_selectedCategory';
      }
    }
    SeoHelper.setSemanticH1('$heading | OJAS INDIA');
  }

  void _resolveInitialCategory() {
    final initial = widget.initialCategory;
    if (initial == null || initial == 'All' || initial.isEmpty) return;
    
    final categories = HomeController.instance.categories;
    if (categories.isEmpty) return;

    final initialLower = initial.toLowerCase().trim();
    
    // 1. Direct name match or slug match with main category
    for (final cat in categories) {
      final String catName = (cat['name'] ?? '').toString().trim();
      final catLower = catName.toLowerCase();
      
      if (catLower == initialLower || 
          UrlHelper.matchesSlug(catName, initial)) {
        _selectedCategory = catName;
        return;
      }
    }

    // 2. Check if initial was passed as a subcategory directly (e.g. /shop/pooja-articles)
    for (final cat in categories) {
      final String catName = (cat['name'] ?? '').toString().trim();
      final List<dynamic> subs = cat['subcategories'] ?? [];
      for (final sub in subs) {
        final String subName = (sub['name'] ?? '').toString().trim();
        if (subName.toLowerCase() == initialLower ||
            UrlHelper.matchesSlug(subName, initial)) {
          _selectedCategory = catName;
          _selectedSubCategory = subName;
          return;
        }
      }
    }
  }

  void _resolveInitialSubCategory() {
    final initialSub = widget.initialSubCategory;
    if (initialSub == null || initialSub == 'All' || initialSub.isEmpty) {
      _selectedSubCategory = 'All';
      return;
    }
    
    final cat = HomeController.instance.categories.firstWhere(
      (c) => (c['name'] ?? '').toString().toLowerCase().trim() == _selectedCategory.toLowerCase().trim() ||
             UrlHelper.matchesSlug((c['name'] ?? '').toString(), _selectedCategory),
      orElse: () => null,
    );
    if (cat == null) return;
    
    final List<dynamic> subs = cat['subcategories'] ?? [];
    final initialSubLower = initialSub.toLowerCase().trim();
    
    // Pass 1: Exact match or slug match
    for (final sub in subs) {
      final String subName = (sub['name'] ?? '').toString().trim();
      if (subName.toLowerCase() == initialSubLower ||
          UrlHelper.matchesSlug(subName, initialSub)) {
        _selectedSubCategory = subName;
        return;
      }
    }

    // Pass 2: Word-based subset match (e.g., 'pooja-thali' matches 'Pooja Thali Sets')
    final initialWords = UrlHelper.slugify(initialSub).split('-').where((w) => w.isNotEmpty).toList();
    if (initialWords.length >= 2) {
      for (final sub in subs) {
        final String subName = (sub['name'] ?? '').toString().trim();
        final subWords = UrlHelper.slugify(subName).split('-').where((w) => w.isNotEmpty).toList();
        if (initialWords.every((w) => subWords.contains(w))) {
          _selectedSubCategory = subName;
          return;
        }
      }
    }
  }

  @override
  void dispose() {
    _searchTextController.dispose();
    super.dispose();
  }

  List<dynamic> get _shopProducts {
    var list = HomeController.instance.shopProducts.toList();
    
    // 0. Filtering by Search Query
    if (_searchQuery.isNotEmpty) {
      final words = _searchQuery.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.isNotEmpty) {
        list = list.where((p) {
          final name = (p['name'] ?? '').toString().toLowerCase();
          final brand = (p['brand'] ?? '').toString().toLowerCase();
          
          final categoryObj = p['category'];
          String category = '';
          if (categoryObj is Map) {
            category = (categoryObj['name'] ?? '').toString().toLowerCase();
          } else if (categoryObj is String) {
            category = categoryObj.toLowerCase();
          }

          final subCatObj = p['subCategory'] ?? p['subcategory'];
          String subCategory = '';
          if (subCatObj is Map) {
            subCategory = (subCatObj['name'] ?? '').toString().toLowerCase();
          } else if (subCatObj != null) {
            subCategory = subCatObj.toString().toLowerCase();
          }

          final variations = p['variations'];
          String variationStr = '';
          if (variations is List) {
            variationStr = variations.map((v) {
              if (v is Map) {
                return '${v['color'] ?? ''} ${v['modelName'] ?? ''} ${v['material'] ?? ''} ${v['weight'] ?? ''} ${v['sku'] ?? ''} ${v['title'] ?? ''}';
              }
              return '';
            }).join(' ').toLowerCase();
          }

          // Match if every search word is found in either name, brand, category, subCategory, or variations
          return words.every((word) =>
              name.contains(word) ||
              brand.contains(word) ||
              category.contains(word) ||
              subCategory.contains(word) ||
              variationStr.contains(word));
        }).toList();
      }
    }
    
    // 1. Filtering by Category
    if (_selectedCategory != 'All') {
      list = list.where((p) {
        final category = p['category'];
        String? catName;
        if (category is Map) {
          catName = category['name']?.toString();
        } else if (category is String) {
          catName = category;
        }
        if (p['categoryName'] != null) {
          catName = p['categoryName'].toString();
        }

        if (catName == null || catName.trim().isEmpty) return false;
        
        final selectedLower = _selectedCategory.toLowerCase().trim();
        final catLower = catName.toLowerCase().trim();
        
        if (selectedLower == catLower) return true;
        if (UrlHelper.matchesSlug(catName, _selectedCategory)) return true;
        
        // Also check if they map to the same category object in HomeController.instance.categories
        final matchedSelectedCat = HomeController.instance.categories.firstWhere(
          (c) => (c['name'] ?? '').toString().toLowerCase().trim() == selectedLower ||
                 (c['_id'] ?? '').toString() == selectedLower ||
                 UrlHelper.matchesSlug((c['name'] ?? '').toString(), _selectedCategory),
          orElse: () => null,
        );
        final matchedProductCat = HomeController.instance.categories.firstWhere(
          (c) => (c['_id'] ?? '').toString().toLowerCase() == catLower ||
                 (c['name'] ?? '').toString().toLowerCase().trim() == catLower ||
                 UrlHelper.matchesSlug((c['name'] ?? '').toString(), catName),
          orElse: () => null,
        );
        if (matchedSelectedCat != null && matchedProductCat != null) {
          if (matchedSelectedCat['_id'] != null && matchedSelectedCat['_id'] == matchedProductCat['_id']) {
            return true;
          }
        }

        return false;
      }).toList();
    }

    // 1.1 Filtering by SubCategory
    if (_selectedSubCategory != 'All') {
      list = list.where((p) {
        final subCategory = p['subCategory'];
        String? subCatName;
        if (subCategory is Map) {
          subCatName = subCategory['name']?.toString();
        } else if (subCategory is String) {
          subCatName = subCategory;
        }
        
        if (subCatName == null || subCatName.trim().isEmpty) return false;

        final selectedLower = _selectedSubCategory.toLowerCase().trim();
        final subCatLower = subCatName.toLowerCase().trim();

        if (selectedLower == subCatLower) return true;
        if (UrlHelper.matchesSlug(subCatName, _selectedSubCategory)) return true;

        // Check if both map to the same subcategory object under the selected category
        final selectedCatObj = HomeController.instance.categories.firstWhere(
          (c) => (c['name'] ?? '').toString().toLowerCase().trim() == _selectedCategory.toLowerCase().trim() ||
                 UrlHelper.matchesSlug((c['name'] ?? '').toString(), _selectedCategory),
          orElse: () => null,
        );

        if (selectedCatObj != null && selectedCatObj['subcategories'] is List) {
          final List<dynamic> subs = selectedCatObj['subcategories'];
          final matchedSelectedSub = subs.firstWhere(
            (s) => (s['name'] ?? '').toString().toLowerCase().trim() == selectedLower ||
                   (s['_id'] ?? '').toString() == selectedLower ||
                   UrlHelper.matchesSlug((s['name'] ?? '').toString(), _selectedSubCategory),
            orElse: () => null,
          );
          final matchedProductSub = subs.firstWhere(
            (s) => (s['name'] ?? '').toString().toLowerCase().trim() == subCatLower ||
                   (s['_id'] ?? '').toString() == subCatLower ||
                   UrlHelper.matchesSlug((s['name'] ?? '').toString(), subCatName),
            orElse: () => null,
          );

          if (matchedSelectedSub != null && matchedProductSub != null) {
            if (matchedSelectedSub['_id'] != null && matchedSelectedSub['_id'] == matchedProductSub['_id']) {
              return true;
            }
          }
        }

        return false;
      }).toList();
    }

    // 2. Filtering by Brand
    if (_selectedBrand != 'All') {
      list = list.where((p) => (p['brand'] ?? '') == _selectedBrand).toList();
    }

    // 3. Filtering by Price
    if (_selectedPrice != 'All') {
      list = list.where((p) {
        final double price = (p['discountPrice'] != null && p['discountPrice'] > 0 
            ? p['discountPrice'] 
            : (p['price'] ?? 0)).toDouble();
            
        switch (_selectedPrice) {
          case '₹0 - ₹200':
            return price >= 0 && price <= 200;
          case '₹200 - ₹500':
            return price >= 200 && price <= 500;
          case '₹500 - ₹1000':
            return price >= 500 && price <= 1000;
          case '₹1000+':
            return price > 1000;
          default:
            return true;
        }
      }).toList();
    }

    // 4. In Stock Only
    if (_inStockOnly) {
      list = list.where((p) => (p['stock'] ?? 0) > 0).toList();
    }

    // 5. Sorting
    switch (_sortBy) {
      case 'Price: Low to High':
        list.sort((a, b) {
          final double pa = (a['discountPrice'] != null && a['discountPrice'] > 0 ? a['discountPrice'] : (a['price'] ?? 0)).toDouble();
          final double pb = (b['discountPrice'] != null && b['discountPrice'] > 0 ? b['discountPrice'] : (b['price'] ?? 0)).toDouble();
          return pa.compareTo(pb);
        });
        break;
      case 'Price: High to Low':
        list.sort((a, b) {
          final double pa = (a['discountPrice'] != null && a['discountPrice'] > 0 ? a['discountPrice'] : (a['price'] ?? 0)).toDouble();
          final double pb = (b['discountPrice'] != null && b['discountPrice'] > 0 ? b['discountPrice'] : (b['price'] ?? 0)).toDouble();
          return pb.compareTo(pa);
        });
        break;
      case 'Featured':
      default:
        // Sort by ID (Newest first)
        list.sort((a, b) => (b['_id'] ?? '').toString().compareTo((a['_id'] ?? '').toString()));
        break;
    }
    
    return list;
  }

  int get _totalPages => (_shopProducts.length / _pageSize).ceil();

  List<dynamic> get _paginatedProducts {
    final fullList = _shopProducts;
    final total = _totalPages;
    if (_currentPage > total && total > 0) {
      _currentPage = total;
    }
    final startIndex = (_currentPage - 1) * _pageSize;
    if (startIndex >= fullList.length || startIndex < 0) return [];
    final endIndex = (startIndex + _pageSize).clamp(0, fullList.length);
    return fullList.sublist(startIndex, endIndex);
  }

  @override
  Widget build(BuildContext context) {
    _syncInitialFilters();
    final bool isMobile = Responsive.isMobile(context);
    final bool isTablet = Responsive.isTablet(context);
    final bool canPop = Navigator.of(context).canPop();

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        debugPrint('⬅️ [SHOP SYSTEM/BROWSER BACK INVOKED]');
        debugPrint('   Current Route: /shop');
        debugPrint('   Can Pop in Stack: false (Direct URL Landing)');
        debugPrint('   Destination: Navigating to Home (/)');
        AppRouter.go(context, '/');
      },
      child: ListenableBuilder(
        listenable: HomeController.instance,
        builder: (context, _) => OjasLayout(
          activeTitle: 'SHOP',
        child: Container(
          color: const Color(0xFFF8FAFC),
          child: CenteredContent(
            horizontalPadding: isMobile ? 16 : 40,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: isMobile ? 20 : 40),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sidebar - hidden on mobile
                  if (!isMobile) ...[
                    _buildSidebar(),
                    const SizedBox(width: 30),
                  ],
                  
                  // Main Content
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTopBar(isMobile),
                        const SizedBox(height: 20),
                        if (HomeController.instance.isLoading)
                          const Center(child: Padding(padding: EdgeInsets.all(100), child: CircularProgressIndicator())),
                        if (!HomeController.instance.isLoading && _shopProducts.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 16),
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 520),
                                padding: const EdgeInsets.all(36),
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.black.withOpacity(0.04),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        color: AppColors.accentOrange.withOpacity(0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.hourglass_top_rounded,
                                        size: 36,
                                        color: AppColors.accentOrange,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Text(
                                      _selectedSubCategory != 'All'
                                          ? '$_selectedSubCategory Products Coming Soon'
                                          : (_selectedCategory != 'All'
                                              ? '$_selectedCategory Products Coming Soon'
                                              : 'Products Coming Soon'),
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.outfit(
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _selectedSubCategory != 'All'
                                          ? 'We are currently adding exciting new products to the $_selectedSubCategory collection. Stay tuned!'
                                          : (_selectedCategory != 'All'
                                              ? 'We are currently adding exciting new products to the $_selectedCategory collection. Stay tuned!'
                                              : 'We are curating high-quality products for this selection. Check back shortly!'),
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        color: const Color(0xFF64748B),
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _selectedCategory = 'All';
                                          _selectedSubCategory = 'All';
                                          _searchQuery = '';
                                          _searchTextController.clear();
                                          _currentPage = 1;
                                        });
                                        _updateBrowserUrl(pushState: true);
                                      },
                                      icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                                      label: const Text('Explore All Products'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0F172A),
                                        foregroundColor: AppColors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (!HomeController.instance.isLoading && _shopProducts.isNotEmpty) ...[
                          LayoutBuilder(
                            builder: (context, constraints) {
                              int crossAxisCount;
                              if (isMobile) {
                                crossAxisCount = 2;
                              } else if (isTablet) {
                                crossAxisCount = constraints.maxWidth > 700 ? 3 : 2;
                              } else if (constraints.maxWidth >= 1200) {
                                crossAxisCount = 5;
                              } else if (constraints.maxWidth >= 900) {
                                crossAxisCount = 4;
                              } else if (constraints.maxWidth >= 600) {
                                crossAxisCount = 3;
                              } else {
                                crossAxisCount = 2;
                              }

                              return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _paginatedProducts.length,
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: isMobile ? 12 : 16,
                                  mainAxisSpacing: isMobile ? 12 : 16,
                                  mainAxisExtent: isMobile ? 380 : 410,
                                ),
                                itemBuilder: (context, index) {
                                  return _ShopProductCard(product: _paginatedProducts[index]);
                                },
                              );
                            },
                          ),
                          _buildPaginationControls(),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

  Widget _buildPaginationControls() {
    final total = _totalPages;
    if (total <= 1) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Align(
        alignment: Alignment.centerRight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Text(
                'Page $_currentPage of $total',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF64748B),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Previous Button
                IconButton(
                  onPressed: _currentPage > 1 
                      ? () => setState(() => _currentPage--) 
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                
                // Page Numbers
                ...List.generate(total, (index) {
                  final page = index + 1;
                  final isCurrent = page == _currentPage;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    child: ElevatedButton(
                      onPressed: () => setState(() => _currentPage = page),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isCurrent ? AppColors.primaryPink : Colors.white,
                        foregroundColor: isCurrent ? Colors.white : const Color(0xFF475569),
                        elevation: 0,
                        side: BorderSide(color: isCurrent ? Colors.transparent : const Color(0xFFCBD5E1)),
                        minimumSize: const Size(40, 40),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('$page', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold)),
                    ),
                  );
                }),

                // Next Button
                IconButton(
                  onPressed: _currentPage < total 
                      ? () => setState(() => _currentPage++) 
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageSizeDropdown() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: Responsive.isMobile(context) ? 8 : 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: [20, 40, 100].contains(_pageSize) ? _pageSize : 20,
          isDense: true,
          dropdownColor: AppColors.white,
          icon: const Icon(Icons.arrow_drop_down, size: 16, color: Color(0xFF64748B)),
          style: GoogleFonts.inter(
            fontSize: 13, 
            color: const Color(0xFF1E293B),
            fontWeight: FontWeight.w500,
          ),
          items: [20, 40, 100].map((v) {
            return DropdownMenuItem(
              value: v, 
              child: Text('Show $v', style: GoogleFonts.inter(color: const Color(0xFF1E293B))),
            );
          }).toList(),
          onChanged: (v) {
            if (v != null) {
              setState(() {
                _pageSize = v;
                _currentPage = 1;
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(bool isMobile) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          isMobile 
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      InkWell(
                        onTap: () {
                          final canPop = Navigator.of(context).canPop();
                          debugPrint('🔘 [SHOP UI BACK BUTTON CLICKED]');
                          debugPrint('   Current Route: /shop');
                          debugPrint('   Can Pop: $canPop');
                          debugPrint('   Target: ${canPop ? "Previous Page in Stack (1-step pop)" : "Home (/)"}');
                          if (canPop) {
                            Navigator.of(context).pop();
                          } else {
                            AppRouter.go(context, '/');
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.arrow_back_rounded, size: 14, color: Color(0xFF1E293B)),
                              const SizedBox(width: 4),
                              Text(
                                'Back',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_shopProducts.length} products',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _buildFilterButton(),
                      _buildSortDropdown(),
                      _buildPageSizeDropdown(),
                    ],
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () {
                          final canPop = Navigator.of(context).canPop();
                          debugPrint('🔘 [SHOP UI BACK BUTTON CLICKED]');
                          debugPrint('   Current Route: /shop');
                          debugPrint('   Can Pop: $canPop');
                          debugPrint('   Target: ${canPop ? "Previous Page in Stack (1-step pop)" : "Home (/)"}');
                          if (canPop) {
                            Navigator.of(context).pop();
                          } else {
                            AppRouter.go(context, '/');
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.arrow_back_rounded, size: 16, color: Color(0xFF1E293B)),
                              const SizedBox(width: 6),
                              Text(
                                'Back',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        '${_shopProducts.length} products found',
                        style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _buildPageSizeDropdown(),
                      const SizedBox(width: 12),
                      _buildSortDropdown(),
                      const SizedBox(width: 12),
                      _buildViewToggles(),
                    ],
                  ),
                ],
              ),
        ],
      ),
    );
  }

  Widget _buildFilterButton() {
    return InkWell(
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (context) => Container(
            height: MediaQuery.of(context).size.height * 0.8,
            padding: const EdgeInsets.all(20),
            color: AppColors.white,
            child: SingleChildScrollView(child: _buildSidebar()),
          ),
        );
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.filter_list, size: 20, color: AppColors.primaryPink),
          const SizedBox(width: 8),
          Text(
            'Filters',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.primaryPink),
          ),
        ],
      ),
    );
  }

  Widget _buildSortDropdown() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: Responsive.isMobile(context) ? 8 : 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _sortBy,
          isDense: true,
          dropdownColor: AppColors.white,
          icon: const Icon(Icons.tune_rounded, size: 16, color: Color(0xFF64748B)),
          style: GoogleFonts.inter(
            fontSize: 13, 
            color: const Color(0xFF1E293B),
            fontWeight: FontWeight.w500,
          ),
          items: ['Featured', 'Price: Low to High', 'Price: High to Low'].map((v) {
            return DropdownMenuItem(
              value: v, 
              child: Text(v, style: GoogleFonts.inter(color: const Color(0xFF1E293B))),
            );
          }).toList(),
          onChanged: (v) => setState(() {
            _sortBy = v!;
            _currentPage = 1;
          }),
        ),
      ),
    );
  }

  Widget _buildViewToggles() {
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.primaryPink,
            borderRadius: BorderRadius.circular(4),
          ),
          padding: const EdgeInsets.all(6),
          child: const Icon(Icons.grid_view, color: AppColors.white, size: 18),
        ),
        const SizedBox(width: 6),
        Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            border: Border.all(color: const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(4),
          ),
          padding: const EdgeInsets.all(6),
          child: const Icon(Icons.view_list, color: AppColors.grey, size: 18),
        ),
      ],
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 250,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sidebarTitle('Search Products'),
          const SizedBox(height: 12),
          Container(
            height: 40,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE2E8F0)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                const Icon(Icons.search, size: 18, color: AppColors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchTextController,
                    onChanged: (v) => setState(() {
                      _searchQuery = v;
                      _currentPage = 1;
                    }),
                    decoration: const InputDecoration(
                      hintText: 'Search...',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    style: GoogleFonts.inter(fontSize: 14, color: AppColors.black),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          
          _sidebarTitle('Categories'),
          _radioGroup(
            ['All', ...HomeController.instance.categories.map((c) => (c['name'] ?? '').toString()).where((n) => n.isNotEmpty)], 
            _selectedCategory, 
            (v) {
              setState(() {
                _selectedCategory = v!;
                _selectedSubCategory = 'All'; // Reset subcategory when category changes
                _currentPage = 1;
              });
              _updateBrowserUrl(pushState: true);
            }
          ),
          
          if (_selectedCategory != 'All') ...[
            const SizedBox(height: 20),
            _sidebarTitle('Subcategories'),
            Builder(
              builder: (context) {
                final cat = HomeController.instance.categories.firstWhere(
                  (c) => (c['name'] ?? '').toString().toLowerCase().trim() == _selectedCategory.toLowerCase().trim() ||
                         UrlHelper.matchesSlug((c['name'] ?? '').toString(), _selectedCategory),
                  orElse: () => {},
                );
                final List<dynamic> subs = cat['subcategories'] ?? [];
                if (subs.isEmpty) return const SizedBox.shrink();
                
                return _radioGroup(
                  ['All', ...subs.map((s) => (s['name'] ?? '').toString()).where((n) => n.isNotEmpty)],
                  _selectedSubCategory,
                  (v) {
                    setState(() {
                      _selectedSubCategory = v!;
                      _currentPage = 1;
                    });
                    _updateBrowserUrl(pushState: true);
                  }
                );
              },
            ),
          ],
          
          const SizedBox(height: 24),
          _sidebarTitle('Price Range'),
          _radioGroup(['All', '₹0 - ₹200', '₹200 - ₹500', '₹500 - ₹1000', '₹1000+'], _selectedPrice, (v) => setState(() {
            _selectedPrice = v!;
            _currentPage = 1;
          })),
          
          const SizedBox(height: 24),
          Row(
            children: [
              SizedBox(
                width: 20, height: 20,
                child: Checkbox(value: _inStockOnly, onChanged: (v) => setState(() {
                  _inStockOnly = v!;
                  _currentPage = 1;
                }), activeColor: AppColors.primaryPink),
              ),
              const SizedBox(width: 12),
              Text('In Stock Only', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF334155))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sidebarTitle(String title) {
    return Text(title, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF1E293B)));
  }

  Widget _radioGroup(List<String> options, String currentValue, ValueChanged<String?> onChanged) {
    return Column(
      children: options.map((option) {
        return InkWell(
          onTap: () => onChanged(option),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 16, height: 16,
                  child: Radio<String>(
                    value: option,
                    groupValue: currentValue,
                    onChanged: onChanged,
                    activeColor: Colors.blueAccent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(option, style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)))),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _ratingGroup(List<String> options, String currentValue, ValueChanged<String?> onChanged) {
    return Column(
      children: [
        // First is "All ratings"
        InkWell(
          onTap: () => onChanged(options[0]),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 16, height: 16,
                  child: Radio<String>(value: options[0], groupValue: currentValue, onChanged: onChanged, activeColor: Colors.blueAccent),
                ),
                const SizedBox(width: 12),
                Text(options[0], style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569))),
              ],
            ),
          ),
        ),
        // Rest are stars
        for (int i = 1; i < options.length; i++)
          InkWell(
            onTap: () => onChanged(options[i]),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 16, height: 16,
                    child: Radio<String>(value: options[i], groupValue: currentValue, onChanged: onChanged, activeColor: Colors.blueAccent),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    children: List.generate(5, (index) {
                      int startsCount = 5 - i;
                      return Icon(
                        index < startsCount ? Icons.star : Icons.star_border,
                        size: 14,
                        color: index < startsCount ? Colors.amber : AppColors.grey400,
                      );
                    }),
                  ),
                  const SizedBox(width: 6),
                  Text('& up', style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569))),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ShopProductCard extends StatelessWidget {
  final dynamic product;

  const _ShopProductCard({required this.product});

  @override
  Widget build(BuildContext context) {
    final bool isMobile = Responsive.isMobile(context);
    final String id = product['_id'] ?? '';
    final String name = product['name'] ?? 'Product';
    // final String vendor = product['brand'] ?? 'Official Store';
    final double price = (product['discountPrice'] != null && product['discountPrice'] > 0 
        ? product['discountPrice'] 
        : (product['price'] ?? 0)).toDouble();
    final double oldPrice = (product['price'] ?? 0).toDouble();
    final int discount = oldPrice > 0 && oldPrice > price ? (((oldPrice - price) / oldPrice) * 100).toInt() : 0;
    final String imageUrl = product['image'] ?? 'https://via.placeholder.com/300';

    return ListenableBuilder(
      listenable: WishlistController.instance,
      builder: (context, _) {
        final bool isWishlisted = WishlistController.instance.isWishlisted(id);
        
        return GestureDetector(
          onTap: () {
            final productModel = ProductModel.fromMap(product);
            AppRouter.pushProduct(context, productModel);
          },
          child: Container(
            decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withOpacity(0.03),
                offset: const Offset(0, 4),
                blurRadius: 12,
              )
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image Box
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: AppColors.white,
                      width: double.infinity,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Image.network(
                            imageUrl,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => Container(
                              color: const Color(0xFFF1F5F9),
                              child: const Center(child: Icon(Icons.image_not_supported_outlined, color: Color(0xFFCBD5E1))),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Discount Badge
                    if (discount > 0)
                      Positioned(
                        top: 10, left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$discount% OFF',
                            style: GoogleFonts.inter(color: AppColors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    // Wishlist Button
                    Positioned(
                      top: 10, right: 10,
                      child: _actionButton(
                        isWishlisted ? Icons.favorite : Icons.favorite_border, 
                        () {
                          if (!SessionService.instance.isLoggedIn) {
                            WishlistController.instance.setPendingProduct(product);
                            AppRouter.push(context, '/login');
                            return;
                          }
                          WishlistController.instance.toggleWishlist(product, context: context);
                        },
                        color: isWishlisted ? AppColors.primaryPink : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              
              Padding(
                padding: EdgeInsets.all(isMobile ? 12 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Text(
                    //   vendor,
                    //   style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8), fontWeight: FontWeight.w600, letterSpacing: 0.5),
                    // ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                       style: GoogleFonts.outfit(
                        fontSize: isMobile ? 13 : 15, 
                        fontWeight: FontWeight.bold, 
                        color: const Color(0xFF0F172A), 
                        height: 1.2
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          '₹${price.ceil()}',
                          style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primaryPink),
                        ),
                        if (discount > 0) ...[
                          const SizedBox(width: 8),
                          Text(
                            '₹${oldPrice.ceil()}',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: AppColors.mrpBrown,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ],
                    ),
                    // Row(
                    //   children: [
                    //     Icon(
                    //       Icons.inventory_2_outlined,
                    //       size: 13,
                    //       color: (product['stock'] ?? 0) > 0 ? AppColors.green600 : AppColors.red600,
                    //     ),
                    //     const SizedBox(width: 4),
                    //     Text(
                    //       (product['stock'] ?? 0) > 0 ? 'In Stock': 'Out of Stock',
                    //       style: GoogleFonts.inter(
                    //         fontSize: 11,
                    //         fontWeight: FontWeight.w600,
                    //         color: (product['stock'] ?? 0) > 0 ? AppColors.green600 : AppColors.red600,
                    //       ),
                    //     ),
                    //     if ((product['moq'] ?? 1) > 1) ...[
                    //       const SizedBox(width: 8),
                    //       Container(
                    //         // padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    //         decoration: BoxDecoration(
                    //           color: AppColors.blue50,
                    //           borderRadius: BorderRadius.circular(4),
                    //           border: Border.all(color: AppColors.blue200),
                    //         ),
                    //         child: Text(
                    //           'MOQ: ${product['moq']}',
                    //           style: GoogleFonts.inter(
                    //             fontSize: 9,
                    //             fontWeight: FontWeight.bold,
                    //             color: AppColors.blue700,
                    //           ),
                    //         ),
                    //       ),
                    //     ],
                    //   ],
                    // ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
                              size: 13,
                              color: (product['stock'] ?? 0) > 0 ? AppColors.green600 : AppColors.red600,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              (product['stock'] ?? 0) > 0 ? 'In Stock': 'Out of Stock',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: (product['stock'] ?? 0) > 0 ? AppColors.green600 : AppColors.red600,
                              ),
                            ),
                          ],
                        ),
                        if ((product['moq'] ?? 1) > 1)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.blue50,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.blue200),
                            ),
                            child: Text(
                              'MOQ: ${product['moq']}',
                              style: GoogleFonts.inter(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: AppColors.blue700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: isMobile ? 8 : 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final bool isLoggedIn = SessionService.instance.isLoggedIn;
                          if (!isLoggedIn) {
                            final int moq = product['moq'] ?? 1;
                            CartController.instance.setPendingItem(id, moq);
                            AppRouter.push(context, '/login');
                            return;
                          }

                          final int moq = product['moq'] ?? 1;
                          final success = await CartController.instance.addToCart(id, moq: moq);
                          if (context.mounted && success) {
                            CartDrawer.showSlider(context, addedProductName: name);
                          }
                        },
                        icon: const Icon(Icons.add_shopping_cart, size: 13),
                        label: Text(
                          'Add to Cart',
                          style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 10),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: AppColors.white,
                          padding: EdgeInsets.symmetric(vertical: isMobile ? 10 : 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
}

  Widget _actionButton(IconData icon, VoidCallback onTap, {Color? color}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.white,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x1A000000), offset: Offset(0, 2), blurRadius: 4)],
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Icon(icon, size: 14, color: color ?? const Color(0xFF475569)),
      ),
    );
  }

