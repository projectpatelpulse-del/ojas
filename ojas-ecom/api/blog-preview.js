const https = require('https');
const http = require('http');
const fs = require('fs');
const path = require('path');

function fetchUrl(url) {
  return new Promise((resolve, reject) => {
    const client = url.startsWith('https') ? https : http;
    client.get(url, (res) => {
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

module.exports = async (req, res) => {
  const { id } = req.query;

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
      const liveDomain = process.env.FRONTEND_URL || 'https://ojasindia.com';
      const htmlRes = await fetchUrl(`${liveDomain}/index.html`);
      if (htmlRes.statusCode === 200) {
        baseHtml = htmlRes.body;
      }
    } catch (e) {
      console.error('Error fetching base index.html for blog preview:', e.message);
    }
  }

  // Ultimate fallback if index.html cannot be read
  if (!baseHtml) {
    baseHtml = '<!DOCTYPE html><html><head><title>OJAS INDIA</title><meta name="description" content="OJAS INDIA"></head><body><div id="loading">Loading...</div></body></html>';
  }

  if (!id) {
    return res.status(200).send(baseHtml);
  }

  try {
    const apiBase = process.env.API_BASE_URL || 'https://api.ojasindia.com/api';
    const backendUrl = `${apiBase}/home/blogs/${encodeURIComponent(id)}`;
    const apiRes = await fetchUrl(backendUrl);

    if (apiRes.statusCode === 200) {
      const responseBody = JSON.parse(apiRes.body);
      const blog = responseBody.data;

      if (blog) {
        const domain = process.env.FRONTEND_URL || 'https://ojasindia.com';
        const blogUrl = `${domain}/blog/${id}`;
        const imageUrl = blog.image || `${domain}/icons/Icon-512.png`;

        // Compute SEO fields with proper fallbacks
        const title = (blog.metaTitle && blog.metaTitle.trim())
          ? blog.metaTitle.trim()
          : `${blog.title || 'Blog Post'} | OJAS INDIA`;

        let fallbackDesc = blog.subtitle && blog.subtitle.trim();
        if (!fallbackDesc && blog.content) {
          fallbackDesc = blog.content.replace(/<[^>]*>?/gm, '').trim();
          if (fallbackDesc.length > 160) {
            fallbackDesc = fallbackDesc.substring(0, 157) + '...';
          }
        }
        const description = (blog.metaDescription && blog.metaDescription.trim())
          ? blog.metaDescription.trim()
          : (fallbackDesc || 'Discover inspiring articles, guides, and spiritual insights on OJAS INDIA.');

        let fallbackKeywords = '';
        if (blog.tags && Array.isArray(blog.tags) && blog.tags.length > 0) {
          fallbackKeywords = blog.tags.join(', ');
        } else {
          fallbackKeywords = `${blog.category || 'General'}, OJAS INDIA, Indian Handicrafts, Spiritual, Pooja Articles`;
        }
        const keywords = (blog.metaKeywords && blog.metaKeywords.trim())
          ? blog.metaKeywords.trim()
          : fallbackKeywords;

        const seoMetaTags = `
  <title>${escapeHtml(title)}</title>
  <meta name="description" content="${escapeHtml(description)}">
  <meta name="keywords" content="${escapeHtml(keywords)}">
  <link rel="canonical" href="${escapeHtml(blogUrl)}" />
  <meta property="og:type" content="article" />
  <meta property="og:title" content="${escapeHtml(title)}" />
  <meta property="og:description" content="${escapeHtml(description)}" />
  <meta property="og:image" content="${escapeHtml(imageUrl)}" />
  <meta property="og:url" content="${escapeHtml(blogUrl)}" />
  <meta name="twitter:card" content="summary_large_image" />
  <meta name="twitter:title" content="${escapeHtml(title)}" />
  <meta name="twitter:description" content="${escapeHtml(description)}" />
  <meta name="twitter:image" content="${escapeHtml(imageUrl)}" />
        `;

        const blogPostingSchema = {
          "@context": "https://schema.org",
          "@type": "BlogPosting",
          "headline": title,
          "description": description,
          "keywords": keywords,
          "image": imageUrl,
          "author": {
            "@type": "Person",
            "name": blog.authorName || "OJAS INDIA"
          },
          "publisher": {
            "@type": "Organization",
            "name": "OJAS INDIA",
            "logo": {
              "@type": "ImageObject",
              "url": `${domain}/icons/Icon-512.png`
            }
          },
          "datePublished": blog.createdAt,
          "dateModified": blog.updatedAt || blog.createdAt,
          "mainEntityOfPage": {
            "@type": "WebPage",
            "@id": blogUrl
          }
        };

        const breadcrumbsSchema = {
          "@context": "https://schema.org",
          "@type": "BreadcrumbList",
          "itemListElement": [
            {
              "@type": "ListItem",
              "position": 1,
              "name": "Home",
              "item": `${domain}/`
            },
            {
              "@type": "ListItem",
              "position": 2,
              "name": "Blog",
              "item": `${domain}/blog`
            },
            {
              "@type": "ListItem",
              "position": 3,
              "name": blog.title || title,
              "item": blogUrl
            }
          ]
        };

        const jsonLd = `\n  <script type="application/ld+json">\n  ${JSON.stringify(blogPostingSchema, null, 2)}\n  </script>\n  <script type="application/ld+json">\n  ${JSON.stringify(breadcrumbsSchema, null, 2)}\n  </script>`;

        let modifiedHtml = baseHtml
          .replace(/<title>.*?<\/title>/gi, '')
          .replace(/<link\s+rel=["']canonical["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']description["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']keywords["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:title["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:description["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:image["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:url["'][^>]*>/gi, '')
          .replace(/<meta\s+property=["']og:type["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:card["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:title["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:description["'][^>]*>/gi, '')
          .replace(/<meta\s+name=["']twitter:image["'][^>]*>/gi, '');

        modifiedHtml = modifiedHtml.replace('<head>', `<head>${seoMetaTags}${jsonLd}`);

        // Inject semantic H1 in <body>
        const semanticH1 = `<div id="seo-page-h1" style="position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0;"><h1>${escapeHtml(blog.title || title)}</h1></div>`;
        modifiedHtml = modifiedHtml.replace('<body>', `<body>\n  ${semanticH1}`);

        return res.status(200).send(modifiedHtml);
      }
    }
  } catch (error) {
    console.error('Error rendering dynamic blog preview:', error);
  }

  res.status(200).send(baseHtml);
};
