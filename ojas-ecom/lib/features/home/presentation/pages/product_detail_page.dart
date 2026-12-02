import 'package:ojas_user/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ojas_user/core/controllers/wishlist_controller.dart';
import 'package:ojas_user/core/widgets/ojas_layout.dart';
import 'package:ojas_user/core/widgets/centered_content.dart';
import 'package:ojas_user/features/home/domain/models/product_model.dart';
import 'package:ojas_user/core/controllers/home_controller.dart';
import 'package:ojas_user/features/home/presentation/widgets/product_card.dart';
import 'package:ojas_user/features/cart/application/cart_controller.dart';
import 'package:ojas_user/core/utils/responsive.dart';
import 'package:ojas_user/core/services/session_service.dart';
import 'package:ojas_user/features/home/presentation/widgets/cart_drawer.dart';
import 'package:ojas_user/core/widgets/youtube_embed_widget.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:ojas_user/features/auth/presentation/pages/auth_screen.dart';
import 'package:ojas_user/core/utils/url_helper.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sizer/sizer.dart';
import 'package:ojas_user/core/routes/app_router.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/services/seo_helper.dart';

class ProductDetailPage extends StatefulWidget {
  final ProductModel? product;
  final String? productId;
  final String? refCode;
  final String? initialVariation;

  const ProductDetailPage({
    super.key,
    this.product,
    this.productId,
    this.refCode,
    this.initialVariation,
  });

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  ProductModel? _loadedProduct;
  bool _isLoading = true;
  String? _errorMessage;

  late String _selectedImageUrl;
  String? _selectedSize;
  String? _selectedColor;
  String? _selectedMaterial;
  String? _selectedWeight;
  String? _selectedVariationTitle;
  late double _currentPrice;
  double? _currentOldPrice;
  late int _currentStock;
  double? _currentWeight;

  ProductModel get product => _loadedProduct ?? widget.product!;

  String _formatWeight(double w) {
    if (w >= 70) {
      return '${w.toStringAsFixed(w.truncateToDouble() == w ? 0 : 2)} GM';
    } else if (w >= 1) {
      return '${w.toStringAsFixed(w.truncateToDouble() == w ? 0 : 2)} KG';
    } else {
      return '${(w * 1000).toStringAsFixed(0)} GM';
    }
  }

  @override
  void initState() {
    super.initState();
    _isLoading = widget.product == null && widget.productId != null;
    if (widget.product != null) {
      _initProductDetails(widget.product!);
      _fetchProductDetails();
    } else if (widget.productId != null) {
      _fetchProductDetails();
    } else {
      _errorMessage = "Product not found";
    }
  }

  @override
  void didUpdateWidget(covariant ProductDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialVariation != oldWidget.initialVariation &&
        widget.initialVariation != null) {
      if (_loadedProduct != null || widget.product != null) {
        _initProductDetails(product);
      }
    }
  }

  void _initProductDetails(ProductModel p) {
    debugPrint('Product Detail - Main Image URL: ${p.imageUrl}');
    _selectedImageUrl = p.imageUrl;
    _currentPrice = p.price;
    _currentStock = p.available ?? 0;
    _currentWeight = p.weight;
    _selectedWeight = null;
    _selectedVariationTitle = null;

    if (p.variations.isNotEmpty) {
      ProductVariation? targetVar;
      if (widget.initialVariation != null && widget.initialVariation!.trim().isNotEmpty) {
        final query = widget.initialVariation!.trim();
        for (final v in p.variations) {
          if (UrlHelper.matchesSlug(v.title, query) ||
              UrlHelper.matchesSlug(v.modelName, query) ||
              UrlHelper.matchesSlug(v.size, query) ||
              UrlHelper.matchesSlug(v.sku, query) ||
              v.id == query ||
              (v.sku != null && v.sku!.toLowerCase() == query.toLowerCase())) {
            targetVar = v;
            break;
          }
        }
      }

      if (targetVar == null) {
        for (final v in p.variations) {
          if ((v.price - p.price).abs() < 0.01) {
            targetVar = v;
            break;
          }
        }
      }

      targetVar ??= p.variations.reduce((a, b) => (a.price > 0 && a.price < b.price) ? a : b);

      _selectedSize = targetVar.modelName;
      _selectedColor = targetVar.color;
      _selectedMaterial = targetVar.material;
      _selectedWeight = targetVar.weightStr;
      _currentPrice = targetVar.price > 0 ? targetVar.price : p.price;
      _currentOldPrice = targetVar.oldPrice ?? p.oldPrice;
      _currentStock = targetVar.stock;
      _currentWeight = targetVar.weight ?? p.weight;
      _selectedVariationTitle = targetVar.title;

      // Extract and initialize variation images
      final List<String> varImages = [];
      if (targetVar.images.isNotEmpty) {
        varImages.addAll(targetVar.images.where((img) => img.isNotEmpty));
      }
      if (targetVar.image != null && targetVar.image!.isNotEmpty && !varImages.contains(targetVar.image)) {
        varImages.insert(0, targetVar.image!);
      }
      _currentVariationImages = varImages;
      if (varImages.isNotEmpty) {
        _selectedImageUrl = varImages[0];
      } else {
        _selectedImageUrl = '';
      }
    } else {
      _currentVariationImages = [];
    }

    // Synchronize browser URL bar to clean category/subcategory/product/variation path
    if (kIsWeb) {
      ProductVariation? currentVar;
      if (p.variations.isNotEmpty) {
        currentVar = p.variations.firstWhere(
          (v) => v.title == _selectedVariationTitle || v.modelName == _selectedSize,
          orElse: () => p.variations.first,
        );
      }
      final browserUrl = UrlHelper.productUrl(
        p, 
        refCode: widget.refCode, 
        variation: currentVar,
      );
      UrlHelper.updateBrowserUrl(browserUrl, pushState: false);

      // Clean SEO canonical URL (without referral/tracking parameters)
      final cleanCanonicalPath = UrlHelper.productUrl(p, variation: currentVar);
      SeoHelper.setCanonical(cleanCanonicalPath);
      SeoHelper.setRobotsDirective(noIndex: false);
      SeoHelper.setSemanticH1(p.name);

      // Dynamic Product Schema & BreadcrumbList Schema for Rich Results
      final bool inStock = (_currentStock > 0);
      final productSchema = {
        "@context": "https://schema.org",
        "@type": "Product",
        "name": p.name,
        "image": p.imageUrl,
        "description": p.shortDescription ?? p.fullDescription ?? p.seoDescription ?? '',
        "sku": p.id,
        "brand": {
          "@type": "Brand",
          "name": "OJAS INDIA"
        },
        "offers": {
          "@type": "Offer",
          "url": "${SeoHelper.domain}$cleanCanonicalPath",
          "priceCurrency": "INR",
          "price": _currentPrice,
          "availability": inStock ? "https://schema.org/InStock" : "https://schema.org/OutOfStock",
          "itemCondition": "https://schema.org/NewCondition"
        }
      };

      final breadcrumbs = [
        {"name": "Home", "url": "/"},
        {"name": "Shop", "url": "/shop"},
      ];
      if (p.category != null && p.category!.isNotEmpty && p.category != 'All') {
        breadcrumbs.add({"name": p.category!, "url": "/shop/${UrlHelper.slugify(p.category!)}"});
      }
      breadcrumbs.add({"name": p.name, "url": cleanCanonicalPath});

      SeoHelper.setJsonLd({
        "@context": "https://schema.org",
        "@graph": [
          productSchema,
          SeoHelper.buildBreadcrumbs(breadcrumbs),
        ]
      });
    }
  }

  @override
  void dispose() {
    SeoHelper.clearDynamicJsonLd();
    super.dispose();
  }

  Future<void> _fetchProductDetails() async {
    final id = widget.productId ?? widget.product?.id;
    if (id == null) return;

    // Check in-memory cached products first for instant display
    final all = HomeController.instance.products.isNotEmpty
        ? HomeController.instance.products
        : HomeController.instance.shopProducts;
    final cached = all.firstWhere(
      (p) {
        final idStr = (p['_id'] ?? p['id'] ?? '').toString();
        final slugStr = (p['slug'] ?? '').toString();
        final nameStr = (p['name'] ?? '').toString();
        final titleStr = (p['title'] ?? '').toString();
        return idStr == id ||
               slugStr == id ||
               UrlHelper.matchesSlug(slugStr, id) ||
               UrlHelper.matchesSlug(nameStr, id) ||
               UrlHelper.matchesSlug(titleStr, id);
      },
      orElse: () => null,
    );

    if (cached != null) {
      try {
        final fetched = ProductModel.fromMap(Map<String, dynamic>.from(cached));
        setState(() {
          _loadedProduct = fetched;
          _initProductDetails(fetched);
          _isLoading = false;
        });
      } catch (_) {}
    }

    setState(() {
      _isLoading = _loadedProduct == null;
      _errorMessage = null;
    });

    try {
      final url =
          '${ApiService.baseUrl}/home/products/$id${widget.refCode != null ? '?ref=${widget.refCode}' : ''}';
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final Map<String, dynamic> body = jsonDecode(response.body);
        if (body['data'] != null) {
          final fetched = ProductModel.fromMap(body['data']);
          if (fetched.status != 'Active') {
            setState(() {
              _errorMessage = "Product is not available";
              _isLoading = false;
            });
            return;
          }
          setState(() {
            _loadedProduct = fetched;
            _initProductDetails(fetched);
            _isLoading = false;
          });
          return;
        }
      }
      setState(() {
        _errorMessage = "Failed to load product details";
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = "Failed to load product details: $e";
        _isLoading = false;
      });
    }
  }

  List<String> _currentVariationImages = [];

  void _updateSelectedVariation() {
    if (product.variations.isEmpty) return;

    var validVars = product.variations.where((v) => v.price > 0 || v.stock > 0).toList();
    if (validVars.isEmpty) validVars = product.variations;

    final match = validVars.firstWhere(
      (v) =>
          (_selectedSize == null || v.modelName == _selectedSize) &&
          (_selectedColor == null || v.color == _selectedColor) &&
          (_selectedMaterial == null || v.material == _selectedMaterial) &&
          (_selectedWeight == null || v.weightStr == _selectedWeight),
      orElse: () => validVars.firstWhere(
        (v) => (_selectedSize == null || v.modelName == _selectedSize),
        orElse: () => validVars[0],
      ),
    );

    setState(() {
      _selectedSize = match.modelName ?? _selectedSize;
      _selectedColor = match.color ?? _selectedColor;
      _selectedMaterial = match.material ?? _selectedMaterial;
      _selectedWeight = match.weightStr ?? _selectedWeight;
      _currentPrice = match.price > 0 ? match.price : product.price;
      _currentOldPrice = match.oldPrice ?? product.oldPrice;
      _currentStock = match.stock;
      _currentWeight = match.weight ?? product.weight;
      _selectedVariationTitle = match.title;

      // Extract all images uploaded for this specific variation
      List<String> varImages = [];
      if (match.images.isNotEmpty) {
        varImages.addAll(match.images.where((img) => img.isNotEmpty));
      }
      if (match.image != null && match.image!.isNotEmpty && !varImages.contains(match.image)) {
        varImages.insert(0, match.image!);
      }

      _currentVariationImages = varImages;

      if (varImages.isNotEmpty) {
        _selectedImageUrl = varImages[0];
      } else {
        _selectedImageUrl = '';
      }
    });

    if (kIsWeb) {
      final canonicalUrl = UrlHelper.productUrl(
        product,
        refCode: widget.refCode,
        variation: match,
      );
      UrlHelper.updateBrowserUrl(canonicalUrl, pushState: false);
    }
  }

  Widget _buildVariationSelectors() {
    if (product.variations.isEmpty) return const SizedBox.shrink();

    final uniqueSizes = product.variations
        .map((v) => v.modelName)
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final uniqueColors = product.variations
        .map((v) => v.color)
        .whereType<String>()
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    final uniqueMaterials = product.variations
        .map((v) => v.material)
        .whereType<String>()
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();

    final allUniqueWeights = product.variations
        .map((v) => v.weightStr)
        .whereType<String>()
        .where((w) => w.isNotEmpty)
        .toSet()
        .toList();

    final customTitles = product.variations
        .map((v) => v.title)
        .whereType<String>()
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();

    final bool hasStandardAttrs = uniqueSizes.isNotEmpty || uniqueColors.isNotEmpty || uniqueMaterials.isNotEmpty || allUniqueWeights.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (uniqueSizes.isNotEmpty) ...[
          RichText(
            text: TextSpan(
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
              children: [
                const TextSpan(text: 'Model: '),
                TextSpan(
                  text: _selectedSize ?? '',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: uniqueSizes.map((size) {
              final isSelected = _selectedSize == size;

              final hasValidPrice = product.variations.any(
                (v) => v.modelName == size && v.price > 0,
              );

              final variation = product.variations.firstWhere(
                (v) => v.modelName == size && v.image != null && v.image!.isNotEmpty,
                orElse: () => product.variations.firstWhere((v) => v.modelName == size, orElse: () => product.variations.first),
              );

              final String? imageUrl = (variation.modelName == size) ? variation.image : null;

              return GestureDetector(
                onTap: hasValidPrice
                    ? () {
                        setState(() {
                          _selectedSize = size;
                          final validForSize = product.variations
                              .where((v) => v.modelName == size && v.price > 0)
                              .toList();
                          if (validForSize.isNotEmpty) {
                            final matchedVar = validForSize.firstWhere(
                              (v) => v.weightStr == _selectedWeight && v.price > 0,
                              orElse: () => validForSize.first,
                            );
                            _selectedWeight = matchedVar.weightStr;
                            _selectedColor = matchedVar.color;
                            _selectedMaterial = matchedVar.material;
                          }
                          _updateSelectedVariation();
                        });
                      }
                    : null,
                child: MouseRegion(
                  cursor: hasValidPrice ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.transparent : (hasValidPrice ? Colors.white : Colors.grey.shade100),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? Colors.blue.shade700
                            : (hasValidPrice ? Colors.grey.shade300 : Colors.grey.shade200),
                        width: isSelected ? 2.5 : 1,
                      ),
                      boxShadow: isSelected
                          ? [BoxShadow(color: Colors.blue.withOpacity(0.15), blurRadius: 4, spreadRadius: 1)]
                          : null,
                    ),
                    padding: const EdgeInsets.all(2),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: imageUrl != null && imageUrl.isNotEmpty
                          ? Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Center(
                                child: Text(
                                  size,
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: hasValidPrice ? Colors.black87 : Colors.grey,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                          : Container(
                              color: Colors.grey.shade100,
                              alignment: Alignment.center,
                              child: Text(
                                size,
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: hasValidPrice ? Colors.black87 : Colors.grey,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],

        if (allUniqueWeights.isNotEmpty) ...[
          Text(
            'Select Weight / Variant Option',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: allUniqueWeights.map((w) {
              final isSelected = _selectedWeight == w;
              String labelText = w;
              final doubleVal = double.tryParse(w);
              if (doubleVal != null) {
                labelText = _formatWeight(doubleVal);
              }

              // Check if weight is valid for currently selected size and has price > 0
              final hasValidPriceForCurrentSelection = product.variations.any(
                (v) =>
                    (_selectedSize == null || v.modelName == _selectedSize) &&
                    v.weightStr == w &&
                    v.price > 0,
              );

              // Check if valid across ANY size
              final hasValidPriceAnywhere = product.variations.any(
                (v) => v.weightStr == w && v.price > 0,
              );

              final bool isValid = hasValidPriceForCurrentSelection;

              return ChoiceChip(
                label: Text(
                  labelText,
                  style: GoogleFonts.inter(
                    color: isSelected
                        ? AppColors.white
                        : (isValid ? AppColors.black87 : AppColors.grey400),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    decoration: isValid ? null : TextDecoration.lineThrough,
                  ),
                ),
                selected: isSelected,
                disabledColor: Colors.grey.shade200,
                onSelected: (isValid || hasValidPriceAnywhere)
                    ? (selected) {
                        if (selected) {
                          setState(() {
                            _selectedWeight = w;
                            final validForWeight = product.variations
                                .where((v) => v.weightStr == w && v.price > 0)
                                .toList();
                            if (validForWeight.isNotEmpty) {
                              final matchedVar = validForWeight.firstWhere(
                                (v) => v.modelName == _selectedSize && v.price > 0,
                                orElse: () => validForWeight.first,
                              );
                              if (matchedVar.modelName != null && matchedVar.modelName!.isNotEmpty) {
                                _selectedSize = matchedVar.modelName;
                              }
                            }
                            _updateSelectedVariation();
                          });
                        }
                      }
                    : null,
                selectedColor: AppColors.primaryPink,
                backgroundColor: isValid ? AppColors.grey100 : Colors.grey.shade200,
                side: BorderSide(
                  color: isSelected
                      ? AppColors.transparent
                      : (isValid ? AppColors.grey300 : Colors.grey.shade300),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],

        if (uniqueColors.isNotEmpty) ...[
          Text(
            'Select Color',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: uniqueColors.map((color) {
              final isSelected = _selectedColor == color;
              final isValid = product.variations.any(
                (v) =>
                    (_selectedSize == null || v.modelName == _selectedSize) &&
                    v.color == color &&
                    v.price > 0,
              );

              return ChoiceChip(
                label: Text(
                  color,
                  style: GoogleFonts.inter(
                    color: isSelected
                        ? AppColors.white
                        : (isValid ? AppColors.black87 : AppColors.grey400),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    decoration: isValid ? null : TextDecoration.lineThrough,
                  ),
                ),
                selected: isSelected,
                disabledColor: Colors.grey.shade200,
                onSelected: isValid
                    ? (selected) {
                        if (selected) {
                          setState(() {
                            _selectedColor = color;
                            _updateSelectedVariation();
                          });
                        }
                      }
                    : null,
                selectedColor: AppColors.primaryPink,
                backgroundColor: isValid ? AppColors.grey100 : Colors.grey.shade200,
                side: BorderSide(
                  color: isSelected
                      ? AppColors.transparent
                      : (isValid ? AppColors.grey300 : Colors.grey.shade300),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],

        if (uniqueMaterials.isNotEmpty) ...[
          Text(
            'Select Material',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: uniqueMaterials.map((mat) {
              final isSelected = _selectedMaterial == mat;
              final isValid = product.variations.any(
                (v) =>
                    (_selectedSize == null || v.modelName == _selectedSize) &&
                    v.material == mat &&
                    v.price > 0,
              );

              return ChoiceChip(
                label: Text(
                  mat,
                  style: GoogleFonts.inter(
                    color: isSelected
                        ? AppColors.white
                        : (isValid ? AppColors.black87 : AppColors.grey400),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    decoration: isValid ? null : TextDecoration.lineThrough,
                  ),
                ),
                selected: isSelected,
                disabledColor: Colors.grey.shade200,
                onSelected: isValid
                    ? (selected) {
                        if (selected) {
                          setState(() {
                            _selectedMaterial = mat;
                            _updateSelectedVariation();
                          });
                        }
                      }
                    : null,
                selectedColor: AppColors.primaryPink,
                backgroundColor: isValid ? AppColors.grey100 : Colors.grey.shade200,
                side: BorderSide(
                  color: isSelected
                      ? AppColors.transparent
                      : (isValid ? AppColors.grey300 : Colors.grey.shade300),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],

        if (!hasStandardAttrs && customTitles.isNotEmpty) ...[
          Text(
            'Select Option',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: customTitles.map((title) {
              final isSelected = _selectedVariationTitle == title;
              return ChoiceChip(
                label: Text(title),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) {
                    final match = product.variations.firstWhere(
                      (v) => v.title == title,
                      orElse: () => product.variations.first,
                    );
                    setState(() {
                      _selectedVariationTitle = title;
                      _selectedSize = match.modelName ?? _selectedSize;
                      _selectedColor = match.color ?? _selectedColor;
                      _selectedMaterial = match.material ?? _selectedMaterial;
                      _selectedWeight = match.weightStr ?? _selectedWeight;
                      _currentPrice = match.price > 0 ? match.price : product.price;
                      _currentOldPrice = match.oldPrice ?? product.oldPrice;
                      _currentStock = match.stock;
                      _currentWeight = match.weight ?? product.weight;
                      final List<String> varImages = [];
                      if (match.images.isNotEmpty) {
                        varImages.addAll(match.images.where((img) => img.isNotEmpty));
                      }
                      if (match.image != null && match.image!.isNotEmpty && !varImages.contains(match.image)) {
                        varImages.insert(0, match.image!);
                      }
                      _currentVariationImages = varImages;
                      _selectedImageUrl = varImages.isNotEmpty ? varImages[0] : '';
                    });

                    if (kIsWeb) {
                      final canonicalUrl = UrlHelper.productUrl(
                        product,
                        refCode: widget.refCode,
                        variation: match,
                      );
                      UrlHelper.updateBrowserUrl(canonicalUrl, pushState: false);
                    }
                  }
                },
                selectedColor: AppColors.primaryPink,
                backgroundColor: AppColors.grey100,
                side: BorderSide(
                  color: isSelected ? AppColors.transparent : AppColors.grey300,
                ),
                labelStyle: GoogleFonts.inter(
                  color: isSelected ? AppColors.white : AppColors.black87,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SessionService.instance,
      builder: (context, _) {
        final token = SessionService.instance.token;
        final refCode = widget.refCode ?? SessionService.instance.refCode;

        if (token == null && refCode != null) {
          return const AuthScreen(isInitialLogin: true);
        }

        if (_isLoading ||
            (_loadedProduct == null &&
                widget.product == null &&
                _errorMessage == null)) {
          return OjasLayout(
            activeTitle: 'PRODUCT DETAIL',
            hideNavigation: false,
            child: const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryPink),
              ),
            ),
          );
        }

        if (_errorMessage != null &&
            _loadedProduct == null &&
            widget.product == null) {
          return OjasLayout(
            activeTitle: 'PRODUCT DETAIL',
            hideNavigation: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 60,
                      color: AppColors.errorRed,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _fetchProductDetails,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryPink,
                      ),
                      child: const Text(
                        'Retry',
                        style: TextStyle(color: AppColors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final bool isMobile = Responsive.isMobile(context);
        
        List<ProductModel> relatedProducts = [];
        if (product.relatedProducts.isNotEmpty) {
          relatedProducts = HomeController.instance.products
              .where((p) => product.relatedProducts.contains(p['_id']))
              .map((p) => ProductModel.fromMap(p))
              .toList();
        }
        
        // Fallback: If no explicit related products, find products in the same category
        if (relatedProducts.isEmpty) {
          relatedProducts = HomeController.instance.products
              .where((p) => p['_id'] != product.id && p['category'] == product.category)
              .take(5)
              .map((p) => ProductModel.fromMap(p))
              .toList();
        }
        
        // Secondary Fallback: If still empty, grab any recent trending products
        if (relatedProducts.isEmpty) {
          relatedProducts = HomeController.instance.products
              .where((p) => p['_id'] != product.id)
              .take(5)
              .map((p) => ProductModel.fromMap(p))
              .toList();
        }

        final bool canPop = GoRouter.of(context).canPop();

        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: (bool didPop, dynamic result) {
            if (didPop) return;
            AppRouter.go(context, '/');
          },
          child: OjasLayout(
            activeTitle: 'PRODUCT DETAIL',
            hideNavigation: false,
            child: CenteredContent(
              horizontalPadding: isMobile ? 16 : 40,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  InkWell(
                    onTap: () {
                      AppRouter.pop(context);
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
                  const SizedBox(height: 20),
                  if (isMobile)
                    _buildMobileLayout(context)
                  else
                    _buildDesktopLayout(context),

                  const SizedBox(height: 60),

                  // Related Products Section
                  if (widget.refCode == null && relatedProducts.isNotEmpty) ...[
                    Text(
                      'Related Products',
                      style: GoogleFonts.outfit(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 24),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: relatedProducts.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: isMobile ? 2 : 5,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: isMobile ? 0.65 : 0.62,
                      ),
                      itemBuilder: (context, index) {
                        return ProductCard(
                          product: relatedProducts[index],
                          onAddToCart: () =>
                              _addToCart(context, relatedProducts[index]),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 60),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<String> get _activeGalleryImages {
    final List<String> gallery = [];
    
    if (product.variations.isNotEmpty) {
      if (_currentVariationImages.isNotEmpty) {
        for (final img in _currentVariationImages) {
          if (img.isNotEmpty && !gallery.contains(img)) {
            gallery.add(img);
          }
        }
      }
    } else {
      if (product.imageUrl.isNotEmpty) {
        gallery.add(product.imageUrl);
      }
      if (product.images.isNotEmpty) {
        for (final img in product.images) {
          if (img.isNotEmpty && !gallery.contains(img)) {
            gallery.add(img);
          }
        }
      }
    }
    
    if (gallery.isEmpty && _selectedImageUrl.isNotEmpty) {
      gallery.add(_selectedImageUrl);
    }
    
    return gallery;
  }

  Widget _buildDesktopLayout(BuildContext context) {
    final displayImages = _activeGalleryImages;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Image Gallery (Left)
        Expanded(
          flex: 1,
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.grey200),
                ),
                clipBehavior: Clip.antiAlias,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: ZoomableProductImage(
                    imageUrl: _selectedImageUrl,
                    allImages: displayImages,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Thumbnails
              if (displayImages.length > 1)
                SizedBox(
                  height: 80,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: displayImages.length,
                    itemBuilder: (context, index) {
                      final imgUrl = displayImages[index];
                      final isSelected = imgUrl == _selectedImageUrl;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedImageUrl = imgUrl),
                        child: Container(
                          width: 80,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.primaryPink
                                  : AppColors.grey300,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.network(
                            imgUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 24, color: AppColors.grey),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 60),
        // Product Info (Right)
        Expanded(flex: 1, child: _buildProductInfo(context)),
      ],
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    final displayImages = _activeGalleryImages;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.grey200),
          ),
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: 1,
            child: ZoomableProductImage(
              imageUrl: _selectedImageUrl,
              allImages: displayImages,
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Thumbnails
        if (displayImages.length > 1)
          SizedBox(
            height: 60,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: displayImages.length,
              itemBuilder: (context, index) {
                final imgUrl = displayImages[index];
                final isSelected = imgUrl == _selectedImageUrl;
                return GestureDetector(
                  onTap: () => setState(() => _selectedImageUrl = imgUrl),
                  child: Container(
                    width: 60,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primaryPink
                            : AppColors.grey300,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.network(
                      imgUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 20, color: AppColors.grey),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 24),
        _buildProductInfo(context),
      ],
    );
  }

  Widget _buildProductInfo(BuildContext context) {
    final bool isMobile = Responsive.isMobile(context);
    final String? specWeight = product.specifications
        ?.firstWhere(
          (s) => s.key.toLowerCase().contains('weight'),
          orElse: () => ProductSpecification(id: '', key: '', value: ''),
        )
        ?.value;
    final bool hasWeight =
        (product.weight != null && product.weight! > 0) ||
        (specWeight != null && specWeight.isNotEmpty);
    final bool hasDimensions =
        (product.length ?? 0) > 0 ||
        (product.width ?? 0) > 0 ||
        (product.height ?? 0) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // if (product.brand != null && product.brand!.isNotEmpty)
        //   Text(
        //     product.brand!.toUpperCase(),
        //     style: GoogleFonts.inter(
        //       fontSize: 14,
        //       fontWeight: FontWeight.w600,
        //       color: AppColors.grey600,
        //       letterSpacing: 1,
        //     ),
        //   ),
        // const SizedBox(height: 8),
         Text(
          _selectedVariationTitle != null && _selectedVariationTitle!.isNotEmpty
              ? "${product.name} - $_selectedVariationTitle"
              : product.name,
          style: GoogleFonts.outfit(
            fontSize: isMobile ? 24 : 32,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Text(
              '₹${_currentPrice.ceil()}',
              style: GoogleFonts.outfit(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: AppColors.primaryPink,
              ),
            ),
            Builder(
              builder: (context) {
                final double? effectiveOldPrice = _currentOldPrice ?? product.oldPrice;
                final bool showDiscount = effectiveOldPrice != null && effectiveOldPrice > _currentPrice;
                final int computedDiscount = showDiscount
                    ? (((effectiveOldPrice - _currentPrice) / effectiveOldPrice) * 100).round()
                    : 0;

                if (!showDiscount) return const SizedBox.shrink();

                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 16),
                    Text(
                      '₹${effectiveOldPrice.ceil()}',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        color: AppColors.mrpBrown,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.red50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '$computedDiscount% OFF',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.errorRed,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(width: 24),
            ElevatedButton.icon(
              onPressed: _currentStock <= 0 ? null : () => _buyNow(context, product),
                  icon: const Icon(Icons.flash_on),
                  label: Text(
                    _currentStock <= 0 ? 'Out of Stock' : 'Buy Now',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _currentStock <= 0 ? AppColors.grey : Colors.orange.shade700,
                    foregroundColor: AppColors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                    minimumSize: Size(6.w, 6.h)
                  ),
                ),
                  
          ],
        ),
        const SizedBox(height: 24),

        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _currentStock > 0
                    ? AppColors.green50
                    : AppColors.red50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _currentStock > 0
                      ? AppColors.green100
                      : AppColors.red100,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 18,
                    color: _currentStock > 0
                        ? AppColors.green700
                        : AppColors.red700,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _currentStock > 0
                        ? 'In Stock: $_currentStock units'
                        : 'Currently Out of Stock',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _currentStock > 0
                          ? AppColors.green700
                          : AppColors.red700,
                    ),
                  ),
                ],
              ),
            ),
            if (() {
              final ProductVariation? currentSelectedVar = (_selectedColor != null || _selectedSize != null || _selectedMaterial != null || _selectedWeight != null) && product.variations.isNotEmpty
                  ? product.variations.firstWhere(
                      (v) =>
                          (_selectedColor == null || v.color == _selectedColor) &&
                          (_selectedSize == null || v.modelName == _selectedSize) &&
                          (_selectedMaterial == null || v.material == _selectedMaterial) &&
                          (_selectedWeight == null || v.weightStr == _selectedWeight),
                      orElse: () => product.variations.first,
                    )
                  : null;
              final int effMoq = product.getEffectiveMoq(currentSelectedVar);
              return effMoq > 1 || product.moqTiers.isNotEmpty;
            }())
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.blue50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.blue100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Builder(
                      builder: (context) {
                        final ProductVariation? currentSelectedVar = (_selectedColor != null || _selectedSize != null || _selectedMaterial != null || _selectedWeight != null) && product.variations.isNotEmpty
                            ? product.variations.firstWhere(
                                (v) =>
                                    (_selectedColor == null || v.color == _selectedColor) &&
                                    (_selectedSize == null || v.modelName == _selectedSize) &&
                                    (_selectedMaterial == null || v.material == _selectedMaterial) &&
                                    (_selectedWeight == null || v.weightStr == _selectedWeight),
                                orElse: () => product.variations.first,
                              )
                            : null;
                        final int effMoq = product.getEffectiveMoq(currentSelectedVar);
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.shopping_basket_outlined,
                              size: 18,
                              color: AppColors.blue700,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Minimum Order Qty (MOQ): $effMoq units',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.blue700,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    if (product.moqTiers.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Volume Discounts:',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.blue800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...product.moqTiers.split(',').map((tier) {
                        final parts = tier.trim().split(':');
                        if (parts.length == 2) {
                          final qty = parts[0].trim();
                          final discount = parts[1].replaceAll('%', '').trim();
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '• Buy $qty+ units, get $discount% off',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppColors.blue900,
                              ),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      }),
                    ] else if (product.moqDiscount > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        '• Buy ${product.moq}+ units, get ${product.moqDiscount.toInt()}% off',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppColors.blue900,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),

        const SizedBox(height: 32),
        _buildVariationSelectors(),
        const SizedBox(height: 16),
        if (product.shortDescription != null &&
            product.shortDescription!.isNotEmpty) ...[
          Text(
            'Highlights',
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 8),
          _buildBulletPoints(product.shortDescription!),
          const SizedBox(height: 24),
        ],

        Text(
          'Product Description',
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
        const SizedBox(height: 12),
        _buildBulletPoints(product.fullDescription ?? 'No detailed description available.'),
        const SizedBox(height: 32),

        // ── Product Video ──────────────────────────────────────────────────
        if (product.youtubeLink != null &&
            product.youtubeLink!.trim().isNotEmpty) ...[
          Text(
            'Product Video',
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 12),
          YoutubeEmbedWidget(youtubeUrl: product.youtubeLink!),
          const SizedBox(height: 32),
        ],

        // Specifications
        if (product.specifications != null &&
            product.specifications!.isNotEmpty) ...[
          Text(
            'Specifications',
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: product.specifications!.map((spec) {
              String displayValue = spec.value;
              final ProductVariation? activeVar = (_selectedColor != null || _selectedSize != null || _selectedMaterial != null || _selectedWeight != null) && product.variations.isNotEmpty
                  ? product.variations.firstWhere(
                      (v) =>
                          (_selectedColor == null || v.color == _selectedColor) &&
                          (_selectedSize == null || (v.size ?? v.modelName) == _selectedSize) &&
                          (_selectedMaterial == null || v.material == _selectedMaterial) &&
                          (_selectedWeight == null || v.weightStr == _selectedWeight),
                      orElse: () => product.variations.first,
                    )
                  : null;

              final keyLower = spec.key.toLowerCase();
              if (keyLower.contains('weight')) {
                if (_selectedWeight != null && _selectedWeight!.isNotEmpty) {
                  displayValue = _selectedWeight!;
                } else if (_currentWeight != null && _currentWeight! > 0) {
                  displayValue = _formatWeight(_currentWeight!);
                }
              } else if (keyLower.contains('size')) {
                if (activeVar?.size != null && activeVar!.size!.trim().isNotEmpty) {
                  displayValue = activeVar.size!;
                }
              } else if (keyLower.contains('model')) {
                if (activeVar?.modelName != null && activeVar!.modelName!.trim().isNotEmpty) {
                  displayValue = activeVar.modelName!;
                } else if (_selectedSize != null && _selectedSize!.isNotEmpty) {
                  displayValue = _selectedSize!;
                }
              } else if (keyLower.contains('color')) {
                if (_selectedColor != null && _selectedColor!.isNotEmpty) {
                  displayValue = _selectedColor!;
                }
              } else if (keyLower.contains('material')) {
                if (_selectedMaterial != null && _selectedMaterial!.isNotEmpty) {
                  displayValue = _selectedMaterial!;
                }
              }

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 8, right: 10),
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryPink,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            color: AppColors.black,
                            height: 1.5,
                          ),
                          children: [
                            TextSpan(
                              text: '${spec.key}: ',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            TextSpan(text: displayValue),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 32),
        ],

        // Dimensions & Weight
        // if (hasWeight || hasDimensions) ...[
        //   Text(
        //     'Dimensions & Weight',
        //     style: GoogleFonts.outfit(
        //       fontSize: 18,
        //       fontWeight: FontWeight.bold,
        //       color: AppColors.black,
        //     ),
        //   ),
        //   const SizedBox(height: 12),
        //   Table(
        //     border: TableBorder.all(color: AppColors.grey200),
        //     columnWidths: const {0: FlexColumnWidth(1), 1: FlexColumnWidth(2)},
        //     children: [
        //       if (hasWeight)
        //         TableRow(
        //           children: [
        //             Padding(
        //               padding: const EdgeInsets.all(12.0),
        //               child: Text(
        //                 'Weight',
        //                 style: GoogleFonts.inter(
        //                   fontSize: 14,
        //                   fontWeight: FontWeight.w600,
        //                   color: AppColors.black,
        //                 ),
        //               ),
        //             ),
        //             Padding(
        //               padding: const EdgeInsets.all(12.0),
        //               child: Builder(
        //                 builder: (context) {
        //                   if (product.weight != null && product.weight! > 0) {
        //                     return Text(
        //                       _formatWeight(product.weight!),
        //                       style: GoogleFonts.inter(
        //                         fontSize: 14,
        //                         color: AppColors.black,
        //                       ),
        //                     );
        //                   }
        //                   if (specWeight != null && specWeight.isNotEmpty) {
        //                     return Text(
        //                       specWeight,
        //                       style: GoogleFonts.inter(
        //                         fontSize: 14,
        //                         color: AppColors.black,
        //                       ),
        //                     );
        //                   }
        //                   return const SizedBox.shrink();
        //                 },
        //               ),
        //             ),
        //           ],
        //         ),
        //       if (hasDimensions)
        //         TableRow(
        //           children: [
        //             Padding(
        //               padding: const EdgeInsets.all(12.0),
        //               child: Text(
        //                 'Dimensions',
        //                 style: GoogleFonts.inter(
        //                   fontSize: 14,
        //                   fontWeight: FontWeight.w600,
        //                   color: AppColors.black,
        //                 ),
        //               ),
        //             ),
        //             Padding(
        //               padding: const EdgeInsets.all(12.0),
        //               child: Text(
        //                 '${product.length} x ${product.width} x ${product.height} cm',
        //                 style: GoogleFonts.inter(
        //                   fontSize: 14,
        //                   color: AppColors.black,
        //                 ),
        //               ),
        //             ),
        //           ],
        //         ),
        //     ],
        //   ),
        //   const SizedBox(height: 32),
        // ],


        // Tags
        // if (product.tags != null && product.tags!.isNotEmpty) ...[
        //   Text(
        //     'Tags',
        //     style: GoogleFonts.outfit(
        //       fontSize: 18,
        //       fontWeight: FontWeight.bold,
        //       color: AppColors.black,
        //     ),
        //   ),
        //   const SizedBox(height: 12),
        //   Wrap(
        //     spacing: 8,
        //     runSpacing: 8,
        //     children: product.tags!.map((tag) {
        //       return Container(
        //         padding: const EdgeInsets.symmetric(
        //           horizontal: 12,
        //           vertical: 6,
        //         ),
        //         decoration: BoxDecoration(
        //           color: AppColors.grey100,
        //           borderRadius: BorderRadius.circular(20),
        //           border: Border.all(color: AppColors.grey300),
        //         ),
        //         child: Text(
        //           tag,
        //           style: GoogleFonts.inter(fontSize: 13, color: AppColors.black),
        //         ),
        //       );
        //     }).toList(),
        //   ),
        //   const SizedBox(height: 40),
        // ],

        // Action Buttons
        isMobile
            ? Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: _currentStock <= 0 ? null : () => _addToCart(context, product),
                      icon: const Icon(Icons.shopping_cart_outlined),
                      label: Text(
                        _currentStock <= 0 ? 'Out of Stock' : 'Add to Cart',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _currentStock <= 0 ? AppColors.grey : AppColors.primaryPink,
                        foregroundColor: AppColors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: ElevatedButton.icon(
                            onPressed: _currentStock <= 0 ? null : () => _buyNow(context, product),
                            icon: const Icon(Icons.flash_on),
                            label: Text(
                              _currentStock <= 0 ? 'Out of Stock' : 'Buy Now',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _currentStock <= 0 ? AppColors.grey : Colors.orange.shade700,
                              foregroundColor: AppColors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _buildWishlistButton(context, product),
                    ],
                  ),
               
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton.icon(
                        onPressed: _currentStock <= 0 ? null : () => _addToCart(context, product),
                        icon: const Icon(Icons.shopping_cart_outlined),
                        label: Text(
                          _currentStock <= 0 ? 'Out of Stock' : 'Add to Cart',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _currentStock <= 0 ? AppColors.grey : AppColors.primaryPink,
                          foregroundColor: AppColors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton.icon(
                        onPressed: _currentStock <= 0 ? null : () => _buyNow(context, product),
                        icon: const Icon(Icons.flash_on),
                        label: Text(
                          _currentStock <= 0 ? 'Out of Stock' : 'Buy Now',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _currentStock <= 0 ? AppColors.grey : Colors.orange.shade700,
                          foregroundColor: AppColors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  _buildWishlistButton(context, product),
                ],
              ),
      ],
    );
  }

  ProductVariation? _resolveSelectedVariation(ProductModel p) {
    if (p.variations.isEmpty) return null;
    if (_selectedVariationTitle != null && _selectedVariationTitle!.isNotEmpty) {
      try {
        return p.variations.firstWhere((v) => v.title == _selectedVariationTitle);
      } catch (_) {}
    }
    if (_selectedColor != null || _selectedSize != null || _selectedMaterial != null || _selectedWeight != null) {
      try {
        return p.variations.firstWhere(
          (v) =>
              (_selectedColor == null || v.color == _selectedColor) &&
              (_selectedSize == null || v.modelName == _selectedSize) &&
              (_selectedMaterial == null || v.material == _selectedMaterial) &&
              (_selectedWeight == null || v.weightStr == _selectedWeight),
        );
      } catch (_) {}
    }
    return p.variations.first;
  }

  Widget _buildWishlistButton(BuildContext context, ProductModel product) {
    return ListenableBuilder(
      listenable: WishlistController.instance,
      builder: (context, _) {
        final currentVar = _resolveSelectedVariation(product);
        final String? varId = currentVar?.id;
        final isWishlisted = WishlistController.instance.isWishlisted(product.id, variationId: varId);

        return Tooltip(
          message: isWishlisted ? 'Remove from Wishlist' : 'Add to Wishlist',
          child: InkWell(
            onTap: () {
              final String? varTitle = currentVar?.title ??
                  (currentVar != null
                      ? [
                          if (currentVar.color != null && currentVar.color!.isNotEmpty) currentVar.color,
                          if (currentVar.modelName != null && currentVar.modelName!.isNotEmpty) currentVar.modelName,
                          if (currentVar.size != null && currentVar.size!.isNotEmpty) currentVar.size,
                          if (currentVar.material != null && currentVar.material!.isNotEmpty) currentVar.material,
                          if (currentVar.weightStr != null && currentVar.weightStr!.isNotEmpty) currentVar.weightStr,
                        ].join(' / ')
                      : null);

              final productMap = {
                '_id': product.id,
                'name': product.name,
                'price': currentVar != null && currentVar.price > 0 ? currentVar.price : product.price,
                'images': currentVar != null && currentVar.image != null && currentVar.image!.isNotEmpty
                    ? [currentVar.image!]
                    : [product.imageUrl],
                'variationId': varId,
                'variationTitle': varTitle,
              };
              if (!SessionService.instance.isLoggedIn) {
                WishlistController.instance.setPendingProduct(productMap);
                AppRouter.push(context, '/login');
                return;
              }
              WishlistController.instance.toggleWishlist(
                productMap,
                variationId: varId,
                context: context,
              );
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                border: Border.all(
                  color: isWishlisted ? AppColors.primaryPink : const Color(0xFFE2E8F0),
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(12),
                color: isWishlisted ? AppColors.primaryPink.withOpacity(0.08) : AppColors.white,
              ),
              child: Icon(
                isWishlisted ? Icons.favorite : Icons.favorite_border_rounded,
                color: isWishlisted ? AppColors.primaryPink : const Color(0xFF64748B),
                size: 24,
              ),
            ),
          ),
        );
      },
    );
  }

/*
  Widget _buildVariationSelectorsOld() {
    if (product.variations.isEmpty) return const SizedBox.shrink();

    final uniqueSizes = product.variations
        .map((v) => v.modelName)
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final uniqueColors = product.variations
        .map((v) => v.color)
        .whereType<String>()
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    final uniqueMaterials = product.variations
        .map((v) => v.material)
        .whereType<String>()
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();

    final uniqueWeights = product.variations
        .map((v) => v.weightStr)
        .whereType<String>()
        .where((w) => w.isNotEmpty)
        .toSet()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (uniqueSizes.isNotEmpty) ...[
          Text(
            'Select Size',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: uniqueSizes.map((size) {
              final isSelected = _selectedSize == size;
              return ChoiceChip(
                label: Text(size),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) {
                    setState(() {
                      _selectedSize = size;
                      final validForSize = product.variations.where((v) => v.modelName == size && (v.price > 0 || v.stock > 0)).toList();
                      if (validForSize.isNotEmpty) {
                         bool hasCurrentWeight = validForSize.any((v) => v.weightStr == _selectedWeight);
                         if (!hasCurrentWeight && validForSize.first.weightStr != null) {
                            _selectedWeight = validForSize.first.weightStr;
                         }
                      }
                      _updateSelectedVariation();
                    });
                  }
                },
                selectedColor: AppColors.primaryPink,
                backgroundColor: AppColors.grey100,
                side: BorderSide(
                  color: isSelected ? AppColors.transparent : AppColors.grey300,
                ),
                labelStyle: GoogleFonts.inter(
                  color: isSelected ? AppColors.white : AppColors.black87,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          // Show weight chips or a single weight label
          Builder(
            builder: (context) {
              final String? specWeight = product.specifications
                  ?.firstWhere(
                    (s) => s.key.toLowerCase().contains('weight'),
                    orElse: () => ProductSpecification(id: '', key: '', value: ''),
                  )
                  ?.value;

              final parsedWeights = <Map<String, String>>[];

              if (parsedWeights.isNotEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      'Select Weight',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: parsedWeights.map((item) {
                        final String weightLabel = item['weight'] ?? '';
                        final String sizeForWeight = item['modelName'] ?? item['size'] ?? '';
                        final isSelected = _selectedSize == sizeForWeight;

                        return ChoiceChip(
                          label: Text(weightLabel),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected && sizeForWeight.isNotEmpty) {
                              setState(() {
                                _selectedSize = sizeForWeight;
                                _updateSelectedVariation();
                              });
                            }
                          },
                          selectedColor: AppColors.primaryPink,
                          backgroundColor: AppColors.grey100,
                          side: BorderSide(
                            color: isSelected ? AppColors.transparent : AppColors.grey300,
                          ),
                          labelStyle: GoogleFonts.inter(
                            color: isSelected ? AppColors.white : AppColors.black87,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                );
              }

              // Fallback if no parsed comma-separated weights list:
              if (uniqueWeights.length > 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      'Select Weight',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: uniqueWeights.map((w) {
                        final isSelected = _selectedWeight == w;
                        String labelText = w;
                        final doubleVal = double.tryParse(w);
                        if (doubleVal != null) {
                          labelText = _formatWeight(doubleVal);
                        }
                        
                        return ChoiceChip(
                          label: Text(labelText),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected) {
                              setState(() {
                                _selectedWeight = w;
                                final validForWeight = product.variations.where((v) => v.weightStr == w && (v.price > 0 || v.stock > 0)).toList();
                                if (validForWeight.isNotEmpty) {
                                   bool hasCurrentSize = validForWeight.any((v) => v.modelName == _selectedSize);
                                   if (!hasCurrentSize && validForWeight.first.modelName != null) {
                                      _selectedSize = validForWeight.first.modelName;
                                   }
                                }
                                _updateSelectedVariation();
                              });
                            }
                          },
                          selectedColor: AppColors.primaryPink,
                          backgroundColor: AppColors.grey100,
                          side: BorderSide(
                            color: isSelected ? AppColors.transparent : AppColors.grey300,
                          ),
                          labelStyle: GoogleFonts.inter(
                            color: isSelected ? AppColors.white : AppColors.black87,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                );
              }

              // Single/Fallback label display:
              if (_currentWeight != null && _currentWeight! > 0) {
                final w = _currentWeight!;
                final display = _formatWeight(w);
                return Padding(
                  padding: const EdgeInsets.only(top: 16.0),
                  child: Row(
                    children: [
                      const Icon(Icons.scale, size: 18, color: AppColors.grey),
                      const SizedBox(width: 8),
                      Text('Weight: $display', style: GoogleFonts.inter(fontSize: 14, color: AppColors.black87, fontWeight: FontWeight.w600)),
                    ],
                  ),
                );
              }

              if (specWeight != null && specWeight.isNotEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 16.0),
                  child: Row(
                    children: [
                      const Icon(Icons.scale, size: 18, color: AppColors.grey),
                      const SizedBox(width: 8),
                      Text('Weight: $specWeight', style: GoogleFonts.inter(fontSize: 14, color: AppColors.black87, fontWeight: FontWeight.w600)),
                    ],
                  ),
                );
              }

              return const SizedBox.shrink();
            },
          ),
        ],
        if (uniqueColors.isNotEmpty) ...[
          Text(
            'Select Color',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: uniqueColors.map((color) {
              final isSelected = _selectedColor == color;
              return ChoiceChip(
                label: Text(color),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) {
                    _selectedColor = color;
                    _updateSelectedVariation();
                  }
                },
                selectedColor: AppColors.primaryPink,
                backgroundColor: AppColors.grey100,
                side: BorderSide(
                  color: isSelected ? AppColors.transparent : AppColors.grey300,
                ),
                labelStyle: GoogleFonts.inter(
                  color: isSelected ? AppColors.white : AppColors.black87,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],
      ]);
  }
*/

  Future<bool> _addToCart(BuildContext context, ProductModel p, {bool showDrawer = true}) async {
    final ProductVariation? selectedVar = _resolveSelectedVariation(p);
    final String? variationId = selectedVar?.id;
    final int effMoq = p.getEffectiveMoq(selectedVar);

    if (!SessionService.instance.isLoggedIn) {
      CartController.instance.setPendingItem(p.id, effMoq);
      AppRouter.push(context, '/login');
      return false;
    }

    final success = await CartController.instance.addToCart(
      p.id,
      quantity: effMoq,
      moq: effMoq,
      variationId: variationId != null && variationId.isNotEmpty ? variationId : null,
    );

    if (context.mounted && success && showDrawer) {
      CartDrawer.showSlider(context, addedProductName: p.name);
    }
    return success;
  }

  Future<void> _buyNow(BuildContext context, ProductModel p) async {
    if (!SessionService.instance.isLoggedIn) {
      final ProductVariation? selectedVar = _resolveSelectedVariation(p);
      final int effMoq = p.getEffectiveMoq(selectedVar);
      CartController.instance.setPendingItem(p.id, effMoq);
      AppRouter.push(context, '/login');
      return;
    }

    final success = await _addToCart(context, p, showDrawer: false);
    if (context.mounted && success) {
      AppRouter.push(context, '/cart');
    }
  }

  Widget _buildBulletPoints(String text) {
    if (text.isEmpty) return const SizedBox.shrink();

    List<String> lines = text
        .split(RegExp(r'\r?\n|(?<=\.|\?|\!)\s*(?=[A-Z\s_]{3,}:)'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (lines.length <= 1 && !text.contains('\n') && text.contains('.')) {
      lines = text
          .split(RegExp(r'\.(?=\s*[A-Z\s_]{3,}:)|\.\s+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    if (lines.isEmpty) {
      return Text(
        'No detailed description available.',
        style: GoogleFonts.inter(
          fontSize: 15,
          color: AppColors.black,
          height: 1.6,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((line) {
        String cleanLine = line;
        if (cleanLine.startsWith('•') ||
            cleanLine.startsWith('-') ||
            cleanLine.startsWith('*') ||
            cleanLine.startsWith('o')) {
          cleanLine = cleanLine.substring(1).trim();
        } else {
          final numMatch = RegExp(r'^\d+[\.\)]\s*').firstMatch(cleanLine);
          if (numMatch != null) {
            cleanLine = cleanLine.substring(numMatch.end).trim();
          }
        }

        if (cleanLine.isEmpty) return const SizedBox.shrink();

        // Append dot back if we split by dot and it's missing
        if (!text.contains('\n') && !cleanLine.endsWith('.')) {
          cleanLine = '$cleanLine.';
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 8, right: 10),
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.primaryPink,
                  shape: BoxShape.circle,
                ),
              ),
              Expanded(
                child: Text(
                  cleanLine,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    color: AppColors.black,
                    height: 1.6,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class ZoomableProductImage extends StatefulWidget {
  final String imageUrl;
  final List<String> allImages;

  const ZoomableProductImage({
    super.key,
    required this.imageUrl,
    required this.allImages,
  });

  @override
  State<ZoomableProductImage> createState() => _ZoomableProductImageState();
}

class _ZoomableProductImageState extends State<ZoomableProductImage>
    with SingleTickerProviderStateMixin {
  late TransformationController _transformationController;
  late AnimationController _animationController;
  Animation<Matrix4>? _animation;

  @override
  void initState() {
    super.initState();
    _transformationController = TransformationController();
    _animationController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addListener(() {
          _transformationController.value = _animation!.value;
        });
  }

  @override
  void dispose() {
    _transformationController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_animationController.isAnimating) return;

    final double currentScale = _transformationController.value
        .getMaxScaleOnAxis();
    final Matrix4 endMatrix;

    if (currentScale > 1.1) {
      endMatrix = Matrix4.identity();
    } else {
      endMatrix = Matrix4.identity()..scale(2.0, 2.0, 1.0);
    }

    _animation =
        Matrix4Tween(
          begin: _transformationController.value,
          end: endMatrix,
        ).animate(
          CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
        );

    _animationController.forward(from: 0.0);
  }

  void _openFullScreenViewer(BuildContext context) {
    final int initialIndex = widget.allImages.indexOf(widget.imageUrl);
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => FullScreenImageViewer(
          imageUrl: widget.imageUrl,
          images: widget.allImages,
          initialIndex: initialIndex != -1 ? initialIndex : 0,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);

    final mainImage = GestureDetector(
      onDoubleTap: _handleDoubleTap,
      onTap: () => _openFullScreenViewer(context),
      child: InteractiveViewer(
        transformationController: _transformationController,
        minScale: 1.0,
        maxScale: 4.0,
        clipBehavior: Clip.hardEdge,
        child: Image.network(
          widget.imageUrl,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => const Center(
            child: Icon(
              Icons.image_not_supported,
              size: 100,
              color: AppColors.grey,
            ),
          ),
        ),
      ),
    );

    if (isMobile) {
      return mainImage;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.zoomIn,
      onHover: (event) {
        // Stop any running reset animations
        if (_animationController.isAnimating) {
          _animationController.stop();
        }
        const scale = 2.0;
        final x = event.localPosition.dx;
        final y = event.localPosition.dy;
        _transformationController.value = Matrix4.identity()
          ..translate(-x * (scale - 1), -y * (scale - 1))
          ..scale(scale);
      },
      onExit: (event) {
        _animation = Matrix4Tween(
          begin: _transformationController.value,
          end: Matrix4.identity(),
        ).animate(
          CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
        );
        _animationController.forward(from: 0.0);
      },
      child: mainImage,
    );
  }
}

class FullScreenImageViewer extends StatefulWidget {
  final String imageUrl;
  final List<String> images;
  final int initialIndex;

  const FullScreenImageViewer({
    super.key,
    required this.imageUrl,
    this.images = const [],
    this.initialIndex = 0,
  });

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late int _currentIndex;
  late List<TransformationController> _transformationControllers;
  late AnimationController _animationController;
  Animation<Matrix4>? _animation;
  int? _animatingIndex;

  @override
  void initState() {
    super.initState();
    final list = widget.images.isNotEmpty ? widget.images : [widget.imageUrl];
    _currentIndex = widget.images.isNotEmpty ? widget.initialIndex : 0;
    _pageController = PageController(initialPage: _currentIndex);
    _transformationControllers = List.generate(
      list.length,
      (_) => TransformationController(),
    );
    _animationController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addListener(() {
          if (_animatingIndex != null) {
            _transformationControllers[_animatingIndex!].value =
                _animation!.value;
          }
        });
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (var controller in _transformationControllers) {
      controller.dispose();
    }
    _animationController.dispose();
    super.dispose();
  }

  void _handleDoubleTap(int index, Offset localPosition) {
    if (_animationController.isAnimating) return;

    _animatingIndex = index;
    final controller = _transformationControllers[index];
    final double currentScale = controller.value.getMaxScaleOnAxis();
    final Matrix4 endMatrix;

    if (currentScale > 1.1) {
      endMatrix = Matrix4.identity();
    } else {
      endMatrix = Matrix4.identity()
        ..translate(-localPosition.dx * 1.5, -localPosition.dy * 1.5, 0.0)
        ..scale(3.0, 3.0, 1.0);
    }

    _animation = Matrix4Tween(begin: controller.value, end: endMatrix).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );

    _animationController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.images.isNotEmpty ? widget.images : [widget.imageUrl];
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        children: [
          // Interactive Image PageView
          Center(
            child: PageView.builder(
              controller: _pageController,
              itemCount: list.length,
              onPageChanged: (index) {
                setState(() {
                  _currentIndex = index;
                  // Reset zoom of other pages when swipe
                  for (int i = 0; i < _transformationControllers.length; i++) {
                    if (i != index) {
                      _transformationControllers[i].value = Matrix4.identity();
                    }
                  }
                });
              },
              itemBuilder: (context, index) {
                return GestureDetector(
                  onDoubleTapDown: (details) =>
                      _handleDoubleTap(index, details.localPosition),
                  child: InteractiveViewer(
                    transformationController: _transformationControllers[index],
                    minScale: 1.0,
                    maxScale: 5.0,
                    child: Image.network(
                      list[index],
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return const Center(
                          child: CircularProgressIndicator(color: AppColors.white),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) =>
                          const Center(
                            child: Icon(
                              Icons.image_not_supported,
                              size: 100,
                              color: AppColors.grey,
                            ),
                          ),
                    ),
                  ),
                );
              },
            ),
          ),
          // Top Bar with Close Button
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.close, color: AppColors.white, size: 30),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                if (list.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '${_currentIndex + 1} / ${list.length}',
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(width: 48), // Spacer to balance close button
              ],
            ),
          ),
          // Bottom Zoom hint
          Positioned(
            bottom: MediaQuery.of(context).padding.bottom + 20,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.zoom_in, color: AppColors.white, size: 16),
                    SizedBox(width: 8),
                    Text(
                      'Pinch or Double-Tap to Zoom',
                      style: TextStyle(color: AppColors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
