import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:ojas_user/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ojas_user/core/widgets/ojas_layout.dart';
import 'package:ojas_user/core/widgets/centered_content.dart';
import 'package:ojas_user/core/utils/responsive.dart';
import 'package:ojas_user/core/controllers/home_controller.dart';
import 'package:ojas_user/features/cart/application/cart_controller.dart';
import 'package:ojas_user/core/controllers/wishlist_controller.dart';
import 'package:ojas_user/core/services/api_service.dart';
import 'package:ojas_user/core/services/session_service.dart';
import 'package:ojas_user/features/home/presentation/widgets/cart_drawer.dart';
import 'package:ojas_user/features/home/domain/models/product_model.dart';
import 'package:ojas_user/core/utils/url_helper.dart';
import 'package:ojas_user/core/routes/app_router.dart';
import '../../../../core/services/seo_helper.dart';

class DealsPage extends StatefulWidget {
  const DealsPage({super.key});

  @override
  State<DealsPage> createState() => _DealsPageState();
}

class _DealsPageState extends State<DealsPage> {
  String _sortBy = 'Highest Discount';
  bool _isGridView = true;

  List<_DealProduct> get _deals {
    final list = HomeController.instance.dealProducts.map((p) => _DealProduct.fromMap(p)).toList();
    
    switch (_sortBy) {
      case 'Lowest Price':
        list.sort((a, b) => a.discountedPrice.compareTo(b.discountedPrice));
        break;
      case 'Highest Price':
        list.sort((a, b) => b.discountedPrice.compareTo(a.discountedPrice));
        break;
      case 'Highest Discount':
        list.sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
        break;
      case 'Newest':
        list.sort((a, b) => b.id.compareTo(a.id));
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    SeoHelper.setCanonical('/deals');
    SeoHelper.setRobotsDirective(noIndex: false);
    SeoHelper.setSemanticH1('Exclusive Deals & Flash Offers - OJAS INDIA');

    final bool isMobile = Responsive.isMobile(context);
    final bool isTablet = Responsive.isTablet(context);
    final bool canPop = Navigator.of(context).canPop();

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        AppRouter.go(context, '/');
      },
      child: ListenableBuilder(
            listenable: HomeController.instance,
            builder: (context, _) {
          final List<_DealProduct> deals = _deals;

          return OjasLayout(
            activeTitle: 'DEALS',
            child: Container(
              color: const Color(0xFFF8FAFC),
              child: Column(
                children: [
                  CenteredContent(
                    horizontalPadding: isMobile ? 16 : 40,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 20),
                        InkWell(
                          onTap: () {
                            if (Navigator.of(context).canPop()) {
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
                        SizedBox(height: isMobile ? 24 : 40),

                      // Header
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.bolt_rounded, color: Color(0xFFEAB308), size: 36),
                              const SizedBox(width: 8),
                              Text(
                                'Hot Deals & Offers',
                                style: GoogleFonts.outfit(
                                  fontSize: isMobile ? 28 : 42,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "Don't miss out on these amazing deals! Limited time offers with incredible savings.",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: isMobile ? 14 : 16, 
                              color: const Color(0xFF64748B),
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 48),

                      if (HomeController.instance.isLoading)
                        const Center(child: Padding(padding: EdgeInsets.all(100), child: CircularProgressIndicator())),
                      
                      if (!HomeController.instance.isLoading && deals.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 60),
                          child: _buildEmptyState(),
                        ),

                      if (!HomeController.instance.isLoading && deals.isNotEmpty) ...[
                        // Filter & Sort Bar
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.black.withOpacity(0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: isMobile 
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '${deals.length} deals found',
                                    style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569), fontWeight: FontWeight.w500),
                                  ),
                                  const SizedBox(height: 16),
                                  _buildSortBar(),
                                ],
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${deals.length} deals found',
                                    style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569), fontWeight: FontWeight.w500),
                                  ),
                                  _buildSortBar(),
                                ],
                              ),
                        ),

                        const SizedBox(height: 40),

                        // Product Grid
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: isMobile ? 1 : (isTablet ? 2 : 3),
                            crossAxisSpacing: 24,
                            mainAxisSpacing: 24,
                            mainAxisExtent: isMobile ? 440 : 450,
                          ),
                          itemCount: deals.length,
                          itemBuilder: (context, index) => _DealCard(product: deals[index]),
                        ),
                      ],

                      const SizedBox(height: 80),
                    ],
                  ),
                ),
                
                // Red Newsletter Section
                const _NeverMissDealSection(),
                const SizedBox(height: 60),
              ],
            ),
          ),
        );
      },
    ),
  );
}

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_offer_outlined, 
              size: 64, 
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No deals found',
            style: GoogleFonts.outfit(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Try selecting a different deal type',
            style: GoogleFonts.inter(
              fontSize: 15,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSortBar() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 190,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.white,
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withOpacity(0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _sortBy,
              isExpanded: true,
              isDense: true,
              dropdownColor: AppColors.white,
              icon: const Icon(Icons.tune_rounded, size: 18, color: Color(0xFF64748B)),
              style: GoogleFonts.inter(
                fontSize: 13, 
                color: const Color(0xFF1E293B),
                fontWeight: FontWeight.w500,
              ),
              items: ['Highest Discount', 'Lowest Price', 'Highest Price', 'Newest'].map((v) {
                return DropdownMenuItem(
                  value: v, 
                  child: Text(v, style: GoogleFonts.inter(color: const Color(0xFF1E293B))),
                );
              }).toList(),
              onChanged: (v) => setState(() => _sortBy = v!),
            ),
          ),
        ),
        const SizedBox(width: 12),
        _ViewToggleBtn(
          icon: Icons.grid_view_rounded,
          isActive: _isGridView,
          onTap: () => setState(() => _isGridView = true),
        ),
        const SizedBox(width: 6),
        _ViewToggleBtn(
          icon: Icons.view_list_rounded,
          isActive: !_isGridView,
          onTap: () => setState(() => _isGridView = false),
        ),
      ],
    );
  }
}

class _NeverMissDealSection extends StatefulWidget {
  const _NeverMissDealSection({super.key});

  @override
  State<_NeverMissDealSection> createState() => _NeverMissDealSectionState();
}

class _NeverMissDealSectionState extends State<_NeverMissDealSection> {
  final _emailController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleGetAlerts() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid email address'),
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final response = await http.post(
        Uri.parse('${ApiService.baseUrl}/home/subscribe'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );

      final data = jsonDecode(response.body);
      if (mounted) {
        if (response.statusCode == 200 || response.statusCode == 201) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Successfully subscribed to deal alerts!'),
              backgroundColor: AppColors.successGreen,
              behavior: SnackBarBehavior.floating,
            ),
          );
          _emailController.clear();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Failed to subscribe.'),
              backgroundColor: AppColors.errorRed,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Error subscribing. Please try again.'),
            backgroundColor: AppColors.errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isMobile = Responsive.isMobile(context);
    
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 40),
      padding: EdgeInsets.symmetric(vertical: 60, horizontal: isMobile ? 24 : 60),
      decoration: BoxDecoration(
        color: AppColors.primaryPink, 
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryPink.withOpacity(0.3),
            blurRadius: 30,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Never Miss a Deal!',
            style: GoogleFonts.outfit(
              fontSize: isMobile ? 28 : 36,
              fontWeight: FontWeight.bold,
              color: AppColors.white,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Get notified about flash sales, exclusive offers, and limited-time deals before anyone else.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: isMobile ? 14 : 16,
              color: AppColors.white.withOpacity(0.9),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 40),
          if (isMobile)
            Column(
              children: [
                _buildEmailInput(),
                const SizedBox(height: 16),
                _buildAlertButton(fullWidth: true),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 400, child: _buildEmailInput()),
                const SizedBox(width: 16),
                _buildAlertButton(),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildEmailInput() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.white.withOpacity(0.2)),
      ),
      child: TextField(
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _handleGetAlerts(),
        style: const TextStyle(color: AppColors.white),
        decoration: InputDecoration(
          hintText: 'Enter your email',
          hintStyle: TextStyle(color: AppColors.white.withOpacity(0.6)),
          border: InputBorder.none,
          icon: Icon(Icons.mail_outline, color: AppColors.white.withOpacity(0.6)),
        ),
      ),
    );
  }

  Widget _buildAlertButton({bool fullWidth = false}) {
    return SizedBox(
      width: fullWidth ? double.infinity : null,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _isSubmitting ? null : _handleGetAlerts,
        icon: _isSubmitting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primaryPink,
                ),
              )
            : const Icon(Icons.flash_on, size: 18),
        label: Text(
          _isSubmitting ? 'Subscribing...' : 'Get Alerts',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.white,
          foregroundColor: AppColors.primaryPink,
          padding: const EdgeInsets.symmetric(horizontal: 32),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
      ),
    );
  }
}

// ─── Model ───────────────────────────────────────────────────────────────────
class _DealProduct {
  final String id;
  final String name;
  final String vendor;
  final String category;
  final String? subCategory;
  final double originalPrice;
  final double discountedPrice;
  final int discountPercent;
  final String badge;
  final bool isWishlisted;
  final double stockPercent;
  final String imageUrl;
  final ProductModel? productModel;
  final Map<String, dynamic> rawMap;

  const _DealProduct({
    required this.id,
    required this.name,
    required this.vendor,
    required this.category,
    this.subCategory,
    required this.originalPrice,
    required this.discountedPrice,
    required this.discountPercent,
    required this.badge,
    required this.isWishlisted,
    required this.stockPercent,
    required this.imageUrl,
    this.productModel,
    this.rawMap = const {},
  });

  factory _DealProduct.fromMap(Map<String, dynamic> p) {
    double oldPrice = (p['price'] ?? 0).toDouble();
    double newPrice = (p['discountPrice'] != null && p['discountPrice'] > 0 ? p['discountPrice'] : oldPrice).toDouble();
    int disc = oldPrice > 0 && oldPrice > newPrice ? (((oldPrice - newPrice) / oldPrice) * 100).toInt() : 0;
    
    // Assign a badge based on discount
    String badge = 'Hot Deal';
    if (disc > 50) {
      badge = 'Flash Sale';
    } else if (disc > 30) badge = 'Best Deal';
    else if (disc > 0) badge = 'Limited Offer';
    else badge = 'New Arrival';

    String? rawImg = p['images'] != null && (p['images'] as List).isNotEmpty 
        ? p['images'][0].toString() 
        : p['image']?.toString();

    ProductModel? model;
    try {
      model = ProductModel.fromMap(p);
    } catch (_) {}

    return _DealProduct(
      id: (p['_id'] ?? p['id'] ?? '').toString(),
      name: p['name'] ?? 'Product',
      vendor: p['brand'] ?? 'Official Store',
      category: p['category'] ?? 'General',
      subCategory: model?.subCategory ?? (p['subCategory'] is Map ? p['subCategory']['name']?.toString() : p['subCategory']?.toString()),
      originalPrice: oldPrice,
      discountedPrice: newPrice,
      discountPercent: disc,
      badge: badge,
      isWishlisted: WishlistController.instance.isWishlisted((p['_id'] ?? p['id'] ?? '').toString()),
      stockPercent: (p['stock'] ?? 10) / 20.0, // Mocking stock percent
      imageUrl: ApiService.formatImageUrl(rawImg),
      productModel: model,
      rawMap: p,
    );
  }
}

// ─── Card ────────────────────────────────────────────────────────────────────
class _DealCard extends StatefulWidget {
  final _DealProduct product;
  const _DealCard({required this.product});

  @override
  State<_DealCard> createState() => _DealCardState();
}

class _DealCardState extends State<_DealCard> {
  bool _isHovered = false;

  void _navigateToDetail() {
    final p = widget.product;
    if (p.id.isEmpty) return;

    final refCode = (p.productModel?.resellerCode != null && p.productModel!.resellerCode!.isNotEmpty)
        ? p.productModel!.resellerCode
        : null;

    if (p.productModel != null) {
      AppRouter.pushProduct(context, p.productModel!, refCode: refCode);
    } else {
      final route = UrlHelper.productUrl({
        'id': p.id,
        'name': p.name,
        'category': p.category,
        'subCategory': p.subCategory,
      }, refCode: refCode);
      AppRouter.push(context, route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return ListenableBuilder(
      listenable: WishlistController.instance,
      builder: (context, _) {
        final bool isWishlisted = WishlistController.instance.isWishlisted(p.id);
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            onTap: _navigateToDetail,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isHovered ? AppColors.primaryPink.withOpacity(0.5) : const Color(0xFFE2E8F0),
                  width: _isHovered ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _isHovered
                        ? AppColors.primaryPink.withOpacity(0.08)
                        : AppColors.black.withOpacity(0.05),
                    blurRadius: _isHovered ? 16 : 12,
                    offset: _isHovered ? const Offset(0, 6) : const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image Area
                  Stack(
                    children: [
                      SizedBox(
                        height: 210,
                        width: double.infinity,
                        child: p.imageUrl.startsWith('http')
                          ? Image.network(
                              p.imageUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.image_not_supported_outlined, size: 60, color: Color(0xFFCBD5E1))),
                            )
                          : Image.asset(
                              p.imageUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.image_not_supported_outlined, size: 60, color: Color(0xFFCBD5E1))),
                            ),
                      ),
                      // Discount badge (top-left)
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primaryPink,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '-${p.discountPercent}%',
                            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.white),
                          ),
                        ),
                      ),
                      // Clearance badge (top-right-ish)
                      Positioned(
                        top: 12,
                        right: 40,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDE9FE),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            p.badge,
                            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF7C3AED)),
                          ),
                        ),
                      ),
                      // Wishlist heart
                      Positioned(
                        top: 8,
                        right: 8,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              final productMap = {
                                '_id': p.id,
                                'name': p.name,
                                'price': p.discountedPrice,
                                'images': [p.imageUrl],
                              };
                              if (!SessionService.instance.isLoggedIn) {
                                WishlistController.instance.setPendingProduct(productMap);
                                AppRouter.push(context, '/login');
                                return;
                              }
                              WishlistController.instance.toggleWishlist(productMap, context: context);
                            },
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isWishlisted ? AppColors.primaryPink : AppColors.white,
                                boxShadow: [BoxShadow(color: AppColors.black.withOpacity(0.08), blurRadius: 4)],
                              ),
                              child: Icon(
                                isWishlisted ? Icons.favorite : Icons.favorite_border,
                                size: 16,
                                color: isWishlisted ? AppColors.white : const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Product Name
                          Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Vendor & Category
                          Text(
                            '${p.vendor} • ${p.category}',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                          ),
                          const SizedBox(height: 8),

                          // Prices
                          Row(
                            children: [
                              Text(
                                '₹${p.discountedPrice.ceil()}',
                                style: GoogleFonts.outfit(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '₹${p.originalPrice.ceil()}',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: const Color(0xFF94A3B8),
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Stock bar
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: p.stockPercent,
                              minHeight: 5,
                              backgroundColor: const Color(0xFFE2E8F0),
                              valueColor: const AlwaysStoppedAnimation(AppColors.primaryPink),
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Limited Stock label
                          Row(
                            children: [
                              const Icon(Icons.local_fire_department_outlined, size: 14, color: AppColors.primaryPink),
                              const SizedBox(width: 4),
                              Text(
                                'Limited Stock left',
                                style: GoogleFonts.inter(fontSize: 12, color: AppColors.primaryPink, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                          
                          const Spacer(), // Pushes the button to the bottom!

                          // Add to Cart button
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                if (!SessionService.instance.isLoggedIn) {
                                  CartController.instance.setPendingItem(p.id, 1);
                                  AppRouter.push(context, '/login');
                                  return;
                                }
                                final success = await CartController.instance.addToCart(p.id);
                                if (context.mounted) {
                                  if (success) {
                                    CartDrawer.showSlider(context, addedProductName: p.name);
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Failed to add to cart.'),
                                        backgroundColor: AppColors.errorRed,
                                        behavior: SnackBarBehavior.floating,
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.shopping_cart_outlined, size: 16),
                              label: Text('Add to Cart', style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryPink,
                                foregroundColor: AppColors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── View toggle button ───────────────────────────────────────────────────────
class _ViewToggleBtn extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;
  const _ViewToggleBtn({required this.icon, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: isActive ? AppColors.primaryPink : AppColors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isActive ? AppColors.primaryPink : const Color(0xFFE2E8F0)),
        ),
        child: Icon(icon, size: 18, color: isActive ? AppColors.white : const Color(0xFF64748B)),
      ),
    );
  }
}
