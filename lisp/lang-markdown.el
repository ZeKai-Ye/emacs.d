;;; lang-markdown.el --- Markdown 写作与预览 -*- lexical-binding: t -*-
;;; Commentary:
;; .md 默认用 gfm-mode（GitHub 风格：任务列表、表格、``` 代码块）。
;;   C-c C-c p    浏览器预览（GitHub 深色样式 + 代码高亮 + 数学公式，需要 pandoc）
;;   C-c C-c l    Emacs 里边写边预览
;;   C-c C-x C-m  隐藏/显示 ** # 等标记
;;   C-c C-x C-i  显示/隐藏图片
;;   C-c C-x t    生成/更新目录
;;   TAB          表格里跳格并对齐；标题上折叠
;;; Code:

(use-package markdown-mode
  :mode (("\\.md\\'" . gfm-mode)
         ("\\.markdown\\'" . gfm-mode))
  :bind (:map markdown-mode-map
              ("C-c C-x t" . markdown-toc-generate-or-refresh-toc))
  :init
  (setq markdown-header-scaling t
        markdown-header-scaling-values '(1.6 1.35 1.15 1.0 1.0 1.0)
        markdown-fontify-code-blocks-natively t
        markdown-enable-math t
        markdown-enable-wiki-links t
        markdown-italic-underscore t
        markdown-asymmetric-header t
        markdown-max-image-size '(800 . 600)
        markdown-list-indent-width 2
        markdown-command "pandoc -f markdown -t html5 --mathjax"
        markdown-css-paths
        '("https://cdn.jsdelivr.net/npm/github-markdown-css/github-markdown-dark.css"
          "https://cdn.jsdelivr.net/npm/highlight.js@11/styles/github-dark.min.css")
        markdown-xhtml-body-preamble
        "<article class=\"markdown-body\" style=\"max-width:900px;margin:2em auto;padding:0 2em\">"
        markdown-xhtml-body-epilogue "</article>"
        markdown-xhtml-header-content
        (concat
         "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
         "<style>body{background:#0d1117}</style>\n"
         "<script src=\"https://cdn.jsdelivr.net/npm/highlight.js@11/lib/highlight.min.js\"></script>\n"
         "<script>document.addEventListener('DOMContentLoaded',()=>hljs.highlightAll());</script>\n"
         "<script src=\"https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js\" async></script>"))
  :hook (markdown-mode . visual-line-mode)
  :config
  (defun zk/markdown-check-pandoc (&rest _)
    (unless (executable-find "pandoc")
      (user-error "预览需要 pandoc：sudo apt install pandoc")))
  (advice-add 'markdown-preview :before #'zk/markdown-check-pandoc)
  (advice-add 'markdown-live-preview-mode :before #'zk/markdown-check-pandoc))

(use-package markdown-toc
  :commands markdown-toc-generate-or-refresh-toc)

(provide 'lang-markdown)
;;; lang-markdown.el ends here
