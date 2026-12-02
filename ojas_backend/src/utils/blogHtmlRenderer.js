const fs = require("fs");
const path = require("path");
const Blog = require("../model/Blog");
const { getBlogSeoMetadata } = require("../controller/BlogController");

function escapeHtml(unsafe) {
  if (!unsafe) return "";
  return String(unsafe).replace(/[<>&'"]/g, (c) => {
    switch (c) {
      case "<": return "&lt;";
      case ">": return "&gt;";
      case "&": return "&amp;";
      case "'": return "&apos;";
      case '"': return "&quot;";
      default: return c;
    }
  });
}

async function renderBlogHtml(blogId) {
  const domain = process.env.FRONTEND_URL || "https://ojasindia.com";

  let baseHtml = "";
  const candidatePaths = [
    "/var/www/ojas/ecom/index.html",
    path.resolve(__dirname, "../../../ojas-ecom/build/web/index.html"),
    path.resolve(__dirname, "../../../ojas-ecom/web/index.html")
  ];

  for (const p of candidatePaths) {
    if (fs.existsSync(p)) {
      try {
        baseHtml = fs.readFileSync(p, "utf8");
        if (baseHtml) break;
      } catch (_) {}
    }
  }

  if (!baseHtml) {
    baseHtml = `<!DOCTYPE html><html><head><title>OJAS INDIA</title><meta name="description" content="OJAS INDIA - Your trusted shopping platform."></head><body><div id="loading">Loading...</div></body></html>`;
  }

  if (!blogId) {
    return baseHtml;
  }

  try {
    const blog = await Blog.findById(blogId).lean();
    if (!blog) {
      return baseHtml;
    }

    const seo = getBlogSeoMetadata(blog);
    const blogUrl = `${domain}/blog/${blog._id}`;
    const imageUrl = blog.image || `${domain}/icons/Icon-512.png`;

    const seoMetaTags = `
  <title>${escapeHtml(seo.metaTitle)}</title>
  <meta name="description" content="${escapeHtml(seo.metaDescription)}">
  <meta name="keywords" content="${escapeHtml(seo.metaKeywords)}">
  <meta property="og:type" content="article" />
  <meta property="og:title" content="${escapeHtml(seo.metaTitle)}" />
  <meta property="og:description" content="${escapeHtml(seo.metaDescription)}" />
  <meta property="og:image" content="${escapeHtml(imageUrl)}" />
  <meta property="og:url" content="${escapeHtml(blogUrl)}" />
  <meta name="twitter:card" content="summary_large_image" />
  <meta name="twitter:title" content="${escapeHtml(seo.metaTitle)}" />
  <meta name="twitter:description" content="${escapeHtml(seo.metaDescription)}" />
  <meta name="twitter:image" content="${escapeHtml(imageUrl)}" />
    `;

    const blogPostingSchema = {
      "@context": "https://schema.org",
      "@type": "BlogPosting",
      "headline": seo.metaTitle,
      "description": seo.metaDescription,
      "keywords": seo.metaKeywords,
      "image": imageUrl,
      "author": {
        "@type": "Person",
        "name": blog.authorName || "OJAS INDIA"
      },
      "datePublished": blog.createdAt,
      "dateModified": blog.updatedAt || blog.createdAt,
      "mainEntityOfPage": {
        "@type": "WebPage",
        "@id": blogUrl
      }
    };

    const jsonLd = `\n  <script type="application/ld+json">\n  ${JSON.stringify(blogPostingSchema, null, 2)}\n  </script>`;

    let modifiedHtml = baseHtml
      .replace(/<title>.*?<\/title>/gi, "")
      .replace(/<meta\s+name=["']description["'][^>]*>/gi, "")
      .replace(/<meta\s+name=["']keywords["'][^>]*>/gi, "")
      .replace(/<meta\s+property=["']og:title["'][^>]*>/gi, "")
      .replace(/<meta\s+property=["']og:description["'][^>]*>/gi, "")
      .replace(/<meta\s+property=["']og:image["'][^>]*>/gi, "")
      .replace(/<meta\s+property=["']og:url["'][^>]*>/gi, "")
      .replace(/<meta\s+property=["']og:type["'][^>]*>/gi, "")
      .replace(/<meta\s+name=["']twitter:card["'][^>]*>/gi, "")
      .replace(/<meta\s+name=["']twitter:title["'][^>]*>/gi, "")
      .replace(/<meta\s+name=["']twitter:description["'][^>]*>/gi, "")
      .replace(/<meta\s+name=["']twitter:image["'][^>]*>/gi, "");

    modifiedHtml = modifiedHtml.replace("<head>", `<head>${seoMetaTags}${jsonLd}`);

    return modifiedHtml;
  } catch (err) {
    console.error("renderBlogHtml error:", err.message);
    return baseHtml;
  }
}

module.exports = {
  renderBlogHtml,
};

