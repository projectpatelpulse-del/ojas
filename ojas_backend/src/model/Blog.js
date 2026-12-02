const mongoose = require('mongoose');

const blogSchema = new mongoose.Schema({
  title: {
    type: String,
    required: true,
    trim: true
  },
  subtitle: {
    type: String,
    trim: true
  },
  content: {
    type: String,
    required: true
  },
  image: {
    type: String,
    required: true
  },
  category: {
    type: String,
    required: true,
    trim: true
  },
  authorName: {
    type: String,
    required: true,
    default: 'Admin'
  },
  authorImage: {
    type: String,
    default: ''
  },
  readingTime: {
    type: String,
    default: '5 min read'
  },
  views: {
    type: Number,
    default: 0
  },
  isFeatured: {
    type: Boolean,
    default: false
  },
  tags: [{
    type: String
  }],
  metaTitle: {
    type: String,
    trim: true,
    default: ''
  },
  metaDescription: {
    type: String,
    trim: true,
    default: ''
  },
  metaKeywords: {
    type: String,
    trim: true,
    default: ''
  }
}, {
  timestamps: true
});

const Blog = mongoose.model('Blog', blogSchema);
module.exports = Blog;
