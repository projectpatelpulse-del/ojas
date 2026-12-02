const https = require('https');
const http = require('http');
const fs = require('fs');
const path = require('path');

const DOMAIN = process.env.FRONTEND_URL || 'https://ojasindia.com';
const API_BASE = process.env.API_BASE_URL || 'https://api.ojasindia.com/api';

function fetchUrl(url) {
  return new Promise((resolve, reject) => {
    const client = url.startsWith('https') ? https : http;
    client.get(url, { timeout: 8000 }, (res) => {
      let data = '';
      res.on('data', (chunk) => {
        data += chunk;
      });
      res.on('end', () => {
        resolve({
          statusCode: res.statusCode,
          body: data
        });
      });
    }).on('error', (err) => {
      reject(err);
    });
  });
}

function escapeHtml(unsafe) {
  if (!unsafe) return '';
  return String(unsafe).replace(/[<>&'"]/g, (c) => {
    switch (c) {
      case '<': return '&lt;';
      case '>': return '&gt;';
      case '&': return '&amp;';
      case "'": return '&apos;';
      case '"': return '&quot;';
      default: return c;
    }
  });
}

function slugify(text) {
  if (!text) return '';
  let str = String(text).trim().toLowerCase();
  if (!str) return '';
  str = str.replace(/&/g, 'and');
  str = str.replace(/[^a-z0-9]+/g, '-');
  str = str.replace(/-+/g, '-').replace(/^-+|-+$/g, '');
  return str;
}

module.exports = async (req, res) => {
  const { id, ref, slug } = req.query;

  res.setHeader('Content-Type', 'text/html; charset=utf-8');

  let baseHtml = '';

  // 1. Try reading base index.html from local build or web directory
  const candidatePaths = [
    path.resolve(__dirname, '../build/web/index.html'),
    path.resolve(__dirname, '../web/index.html')
  ];

  for (const p of candidatePaths) {
    if (fs.existsSync(p)) {
      try {
        baseHtml = fs.readFileSync(p, 'utf8');
        break;
      } catch (_) {}
    }
  }

  // Fallback to fetching live index.html if local file not found
  if (!baseHtml) {
    try {
      const htmlRes = await fetchUrl(`${DOMAIN}/index.html`);
      if (htmlRes.statusCode === 200) {
        baseHtml = htmlRes.body;
      }
    } catch (e) {
      console.error('Error fetching base index.html for product preview:', e.message);
    }
  }

  if (!baseHtml) {
    baseHtml = `<!DOCTYPE html><html><head><title>OJAS INDIA</title><meta name="description" content="OJAS INDIA"></head><body><div id="loading">Loading...</div></body></html>`;
  }

  // Determine lookup identifier (id or last segment of slug)
  let lookupId = id;
  let fullSlugPath = '';
  if (slug) {
    if (Array.isArray(slug)) {
      fullSlugPath = slug.join('/');
      lookupId = lookupId || slug[slug.length - 1];
    } else {
      fullSlugPath = String(slug);
      const parts = fullSlugPath.split('/').filter(Boolean);
      lookupId = lookupId || parts[parts.length - 1];
    }
  }

  if (!lookupId) {
    return res.status(200).send(baseHtml);
  }

  try {
    const backendUrl = `${API_BASE}/home/products/${encodeURIComponent(lookupId)}` + (ref ? `?ref=${encodeURIComponent(ref)}` : '');
    const apiRes = await fetchUrl(backendUrl);

    if (apiRes.statusCode === 200) {
      const responseBody = JSON.parse(apiRes.body);
      const product = responseBody.data;

      if (product) {
        const title = product.name || 'Product';
        const price = product.sellingPrice || product.price || 0;
        const description = product.shortDescription || product.description || 'Discover exquisite handcrafted items and pooja essentials on OJAS INDIA.';
        const imageUrl = product.imageUrl || product.image || `${DOMAIN}/icons/Icon-512.png`;

        // Compute clean canonical URL (without ref or tracking query parameters)
        let productCanonicalPath = '/product/';
        if (fullSlugPath) {
          productCanonicalPath += fullSlugPath;
        } else {
          const catName = typeof product.category === 'object' ? product.category?.name : product.category;
          const subName = typeof product.subCategory === 'object' ? product.subCategory?.name : product.subCategory;
          const catSlug = slugify(catName);
          const subCatSlug = slugify(subName);
          const prodSlug = slugify(product.slug || product.name || lookupId);

          if (catSlug) {
            productCanonicalPath += `${catSlug}/`;
            if (subCatSlug) {
              productCanonicalPath += `${subCatSlug}/`;
            }
          }
          productCanonicalPath += prodSlug;
        }
        const canonicalUrl = `${DOMAIN}${productCanonicalPath.startsWith('/') ? productCanonicalPath : '/' + productCanonicalPath}`;

        const formattedDescription = `Price: ₹${Math.ceil(price)} | ${description.substring(0, 150)}${description.length > 150 ? '...' : ''}`;

        const ogMetaTags = `
  <title>${escapeHtml(title)} | OJAS INDIA</title>
  <meta name="description" content="${escapeHtml(formattedDescription)}">
  <link rel="canonical" href="${escapeHtml(canonicalUrl)}" />
  <meta property="og:type" content="product" />
  <meta property="og:title" content="${escapeHtml(title)} | OJAS INDIA" />
  <meta property="og:description" content="${escapeHtml(formattedDescription)}" />
  <meta property="og:image" content="${escapeHtml(imageUrl)}" />
  <meta property="og:url" content="${escapeHtml(canonicalUrl)}" />
  <meta name="twitter:card" content="summary_large_image" />
  <meta name="twitter:title" content="${escapeHtml(title)} | OJAS INDIA" />
  <meta name="twitter:description" content="${escapeHtml(formattedDescription)}" />
  <meta name="twitter:image" content="${escapeHtml(imageUrl)}" />
        `;

        const isAvailable = (product.stockQuantity === undefined || product.stockQuantity > 0) && product.inStock !== false;

        const productSchema = {
          "@context": "https://schema.org",
          "@type": "Product",
          "name": title,
          "image": imageUrl,
          "description": description ? description.substring(0, 300) : '',
          "sku": String(product._id || lookupId),
          "brand": {
            "@type": "Brand",
            "name": "OJAS INDIA"
          },
          "offers": {
            "@type": "Offer",
            "url": canonicalUrl,
            "priceCurrency": "INR",
            "price": Math.ceil(price),
            "availability": isAvailable ? "https://schema.org/InStock" : "https://schema.org/OutOfStock",
            "itemCondition": "https://schema.org/NewCondition"
          }
        };

        const breadcrumbs = [
          { name: "Home", url: `${DOMAIN}/` },
          { name: "Shop", url: `${DOMAIN}/shop` }
        ];

        const catName = typeof product.category === 'object' ? product.category?.name : product.category;
        if (catName && catName !== 'All') {
          breadcrumbs.push({
            name: catName,
            url: `${DOMAIN}/shop/${slugify(catName)}`
          });
        }
        breadcrumbs.push({
          name: title,
          url: canonicalUrl
        });

        const breadcrumbSchema = {
          "@context": "https://schema.org",
          "@type": "BreadcrumbList",
          "itemListElement": breadcrumbs.map((crumb, idx) => ({
            "@type": "ListItem",
            "position": idx + 1,
            "name": crumb.name,
            "item": crumb.url
          }))
        };

        const jsonLd = `\n  <script type="application/ld+json">\n  ${JSON.stringify(productSchema, null, 2)}\n  </script>\n  <script type="application/ld+json">\n  ${JSON.stringify(breadcrumbSchema, null, 2)}\n  </script>`;

        let modifiedHtml = baseHtml
          .replace(/<title>.*?<\/title>/gi, '')
          .replace(/<link\s+rel=["']canonical["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']description["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:title["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:description["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:image["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:url["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:type["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:card["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:title["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:description["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:image["'][^>]*>/gi, '');

        if (process.env.GTM_ID && process.env.GTM_ID !== 'GTM-XXXXXXX') {
          modifiedHtml = modifiedHtml.replace(/GTM-XXXXXXX/g, process.env.GTM_ID);
        }

        // Inject meta and schema in <head>
        modifiedHtml = modifiedHtml.replace('<head>', `<head>${ogMetaTags}${jsonLd}`);

        // Inject semantic H1 in <body>
        const semanticH1 = `<div id="seo-page-h1" style="position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0;"><h1>${escapeHtml(title)}</h1></div>`;
        modifiedHtml = modifiedHtml.replace('<body>', `<body>\n  ${semanticH1}`);

        return res.status(200).send(modifiedHtml);
      }
    }
  } catch (error) {
    console.error('Error rendering dynamic product preview:', error);
  }

  res.status(200).send(baseHtml);
};
