;;; tool-papers.el --- 论文阅读与管理（预留，默认未启用） -*- lexical-binding: t -*-
;;; Commentary:
;; 推荐流程：
;;   1. 文献统一用 Zotero 管理（Windows 上装 Zotero + Better BibTeX 插件），
;;      让 Better BibTeX 自动导出 library.bib 到一个 WSL 也能读的位置，
;;      并在 local.el 里设置 zk/bib-file 和 zk/papers-directory（PDF 所在目录）。
;;   2. Emacs 里用 citar 搜索文献、打开 PDF、插入引用。
;;   3. 用 org-noter 边读 PDF 边记笔记，笔记和 PDF 页码对应，存进 denote 笔记目录。
;; 启用：在 init.el 里取消 (require 'tool-papers) 的注释。
;;
;;   C-c n p   搜索文献（打开 PDF / 笔记 / 插入引用）
;;   PDF 里 i  在当前页插入一条 org-noter 笔记
;;; Code:

(defvar zk/bib-file (expand-file-name "~/papers/library.bib")
  "Zotero（Better BibTeX）导出的 bib 文件。")

(defvar zk/papers-directory (expand-file-name "~/papers/")
  "论文 PDF 所在目录。")

(use-package citar
  :bind ("C-c n p" . citar-open)
  :init
  (setq citar-bibliography (list zk/bib-file)
        citar-library-paths (list zk/papers-directory)
        citar-notes-paths (list zk/notes-directory)
        org-cite-global-bibliography (list zk/bib-file)
        org-cite-insert-processor 'citar
        org-cite-follow-processor 'citar
        org-cite-activate-processor 'citar))

(use-package citar-embark
  :after (citar embark)
  :config (citar-embark-mode 1))

;; 论文笔记也用 denote 管理（每篇论文一条笔记，带 paper 标签）
(use-package citar-denote
  :after citar
  :demand t
  :config (citar-denote-mode 1))

(use-package org-noter
  :init
  (setq org-noter-notes-search-path (list zk/notes-directory)
        org-noter-always-create-frame nil
        org-noter-doc-split-fraction '(0.6 . 0.4)))

(provide 'tool-papers)
;;; tool-papers.el ends here
