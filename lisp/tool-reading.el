;;; tool-reading.el --- 阅读：PDF、epub、API 文档、网页 -*- lexical-binding: t -*-
;;; Commentary:
;; PDF（pdf-tools）：比 Emacs 自带的 doc-view 清晰、快，能搜索、高亮批注。
;;   第一次打开 PDF 时会编译 epdfinfo（需要：sudo apt install libpoppler-glib-dev
;;   libpoppler-private-dev build-essential pkg-config）。
;;   PDF 里：n/p 翻页  +/- 缩放  W 适应宽度  C-s 搜索  o 目录
;;           C-c C-a h 高亮  C-c C-a t 加文字批注
;;           M-x pdf-view-midnight-minor-mode  深色阅读（会反色，图片也会变）
;; epub（nov.el）：直接在 Emacs 里读电子书，正文居中。
;; API 文档（devdocs）：C/C++/Linux 手册等离线文档，C-c D 查当前符号。
;;   第一次用先 M-x devdocs-install 选要下载的文档集（如 c、cpp、bash）。
;; 网页：M-x eww 用内置浏览器读纯文字网页，R 进入阅读模式。
;;; Code:

(use-package pdf-tools
  :mode ("\\.pdf\\'" . pdf-view-mode)
  :magic ("%PDF" . pdf-view-mode)
  :init
  (setq-default pdf-view-display-size 'fit-width)
  (setq pdf-view-use-scaling t                 ; 高分屏清晰
        pdf-view-resize-factor 1.1
        pdf-annot-activate-created-annotations t)
  :config
  (pdf-tools-install :no-query))

;; 边读边记：读书笔记里 C-c n o，左边 PDF、右边笔记；PDF 里按 i 在当前页插入一条笔记，
;; 笔记会记住对应页码，之后在笔记里移动光标，PDF 会自动翻到对应位置
(defun zk/noter-drop-broken-elc ()
  "删掉 org-noter 编译出的空壳 .elc。
本机 MELPA 版 org-noter 的 modules/org-noter-pdf.elc 编译后只有一百多字节，
加载它会报 failed to provide feature；删掉后 Emacs 直接读 .el，功能不受影响。
包升级后会重新编译出空壳，所以每次启动都检查一下（只是一次文件匹配，很快）。"
  (dolist (elc (file-expand-wildcards
                (expand-file-name "org-noter-*/modules/*.elc" package-user-dir)))
    (when (< (file-attribute-size (file-attributes elc)) 1024)
      (ignore-errors (delete-file elc)))))

(use-package org-noter
  :init
  (zk/noter-drop-broken-elc)
  (setq org-noter-notes-search-path (list zk/notes-directory)
        org-noter-always-create-frame nil
        org-noter-doc-split-fraction '(0.55 . 0.45)
        org-noter-auto-save-last-location t
        org-noter-insert-note-no-questions t))

;; 记住每个 PDF 读到哪一页
(use-package saveplace-pdf-view
  :after pdf-tools
  :demand t)

(use-package nov
  :mode ("\\.epub\\'" . nov-mode)
  :init
  (setq nov-text-width t
        nov-variable-pitch nil)
  :hook (nov-mode . (lambda ()
                      (visual-line-mode 1)
                      (when (fboundp 'olivetti-mode) (olivetti-mode 1)))))

(defun zk/devdocs-c () (setq-local devdocs-current-docs '("c")))
(defun zk/devdocs-cpp () (setq-local devdocs-current-docs '("cpp" "c")))
(dolist (h '(c-mode-hook c-ts-mode-hook)) (add-hook h #'zk/devdocs-c))
(dolist (h '(c++-mode-hook c++-ts-mode-hook)) (add-hook h #'zk/devdocs-cpp))

(use-package devdocs
  :bind ("C-c D" . devdocs-lookup))

(use-package eww
  :ensure nil
  :init
  (setq eww-search-prefix "https://html.duckduckgo.com/html/?q="
        shr-use-fonts nil
        shr-max-width 90
        shr-indentation 2))

;; NGA 论坛阅读器（本地开发的包，在 local.el 的 zk/local-packages 里登记路径）
(when (locate-library "nga-reader")
  (dolist (cmd '(nga-reader nga-reader-side-window nga-reader-other-frame))
    (autoload cmd "nga-reader" nil t))
  (global-set-key (kbd "C-c w") #'nga-reader)) ; C-c g 留给 git

;; Info 手册（Emacs、Org、gdb、glibc 等）：C-h i
(use-package info-colors
  :hook (Info-selection . info-colors-fontify-node))

(provide 'tool-reading)
;;; tool-reading.el ends here
