;;; core-ui.el --- 外观：主题、字体、状态栏、图标、文件树 -*- lexical-binding: t -*-
;;; Commentary:
;; VS Code Dark+ 风格。字体按候选列表自动选择，可在 local.el 里指定。
;;
;; 快捷键：
;;   F8 / C-x t t  文件树        M-0  跳到文件树
;;   C-c z         专注写作（正文居中）
;;   C-x C-=/-     放大/缩小所有窗口的字号
;;; Code:

;;; 主题
(use-package vscode-dark-plus-theme
  :demand t
  :config
  (load-theme 'vscode-dark-plus t))

;;; 字体：英文等宽 + 中文按 2:1 宽度对齐
(defun zk/setup-fonts (&optional frame)
  "设置英文和中文字体。FRAME 为新建的 frame（守护进程模式）。"
  (when (display-graphic-p frame)
    (with-selected-frame (or frame (selected-frame))
      (let ((latin (or zk/font-latin (zk/first-installed-font zk/font-latin-candidates)))
            (cjk (or zk/font-cjk (zk/first-installed-font zk/font-cjk-candidates))))
        (when latin
          (set-face-attribute 'default nil :family latin :height zk/font-size)
          (set-face-attribute 'fixed-pitch nil :family latin))
        (when cjk
          (dolist (charset '(han cjk-misc kana bopomofo))
            (set-fontset-font t charset (font-spec :family cjk)))
          ;; 非更纱等"等宽中文字体"时，把中文放大一点，让一个汉字≈两个英文字符宽
          (unless (string-match-p "Sarasa\\|Mono CJK\\|WenKai Mono" cjk)
            (setq face-font-rescale-alist `((,cjk . 1.2)))))
        ;; Emoji：用系统自带的彩色字体
        (when-let* ((emoji (zk/first-installed-font
                            '("Noto Color Emoji" "Segoe UI Emoji" "Apple Color Emoji"))))
          (set-fontset-font t 'emoji (font-spec :family emoji) nil 'prepend))))))

(if (daemonp)
    (add-hook 'server-after-make-frame-hook #'zk/setup-fonts)
  (zk/setup-fonts))

;;; 行距、光标、行号、当前行
(setq-default line-spacing 0.12
              cursor-type 'bar)
(setq display-line-numbers-type t
      display-line-numbers-width 3)
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'conf-mode-hook #'display-line-numbers-mode)
(add-hook 'prog-mode-hook #'hl-line-mode)
(blink-cursor-mode -1)

;;; 图标：需要 Nerd Font（M-x nerd-icons-install-fonts，装一次即可）
(defun zk/nerd-font-p ()
  (and (display-graphic-p)
       (find-font (font-spec :family "Symbols Nerd Font Mono"))))

(use-package nerd-icons)

(use-package nerd-icons-dired
  :hook (dired-mode . (lambda () (when (zk/nerd-font-p) (nerd-icons-dired-mode 1)))))

(use-package nerd-icons-completion
  :after marginalia
  :config
  (when (zk/nerd-font-p)
    (nerd-icons-completion-mode 1)
    (nerd-icons-completion-marginalia-setup)))

;;; 状态栏
(use-package doom-modeline
  :hook (after-init . doom-modeline-mode)
  :init
  (setq doom-modeline-height 26
        doom-modeline-bar-width 4
        doom-modeline-buffer-file-name-style 'relative-from-project
        doom-modeline-buffer-encoding 'nondefault
        doom-modeline-vcs-max-length 20
        doom-modeline-minor-modes nil)
  :config
  (setq doom-modeline-icon (and (zk/nerd-font-p) t)))

;;; 留白
(use-package spacious-padding
  :if (display-graphic-p)
  :hook (after-init . spacious-padding-mode)
  :init
  (setq spacious-padding-widths
        '(:internal-border-width 10 :header-line-width 4 :mode-line-width 4
          :tab-width 4 :right-divider-width 12 :scroll-bar-width 0 :fringe-width 8)))

;;; 彩色括号、缩进线
(use-package rainbow-delimiters
  :hook (prog-mode . rainbow-delimiters-mode))

(use-package indent-bars
  :hook ((c-mode c++-mode c-ts-mode c++-ts-mode python-mode python-ts-mode
                 yaml-mode yaml-ts-mode json-ts-mode) . indent-bars-mode)
  :init
  (setq indent-bars-pattern "."
        indent-bars-width-frac 0.1
        indent-bars-pad-frac 0.1
        indent-bars-zigzag nil
        indent-bars-color '(highlight :face-bg t :blend 0.2)
        indent-bars-highlight-current-depth '(:blend 0.6)
        indent-bars-display-on-blank-lines t))

;;; 跳转后高亮当前行
(use-package pulsar
  :hook (after-init . pulsar-global-mode))

;;; TODO / FIXME 高亮
(use-package hl-todo
  :hook ((prog-mode org-mode markdown-mode) . hl-todo-mode))

;;; 顶部路径栏：文件 › 函数
(use-package breadcrumb
  :hook (prog-mode . breadcrumb-local-mode))

;;; 文件树
(use-package treemacs
  :bind (("<f8>" . treemacs)
         ("C-x t t" . treemacs)
         ("M-0" . treemacs-select-window))
  :init
  (setq treemacs-width 32
        treemacs-is-never-other-window t
        treemacs-sorting 'alphabetic-case-insensitive-asc)
  :config
  (treemacs-follow-mode 1)
  (treemacs-project-follow-mode 1)
  (treemacs-filewatch-mode 1)
  (treemacs-fringe-indicator-mode 'always)
  (treemacs-git-mode 'simple)
  (treemacs-hide-gitignored-files-mode 1)
  (when (zk/nerd-font-p)
    (require 'treemacs-nerd-icons)
    (treemacs-load-theme "nerd-icons")))

(use-package treemacs-nerd-icons
  :after treemacs)

(use-package treemacs-magit
  :after (treemacs magit))

;;; 专注写作：正文居中
(use-package olivetti
  :bind ("C-c z" . olivetti-mode)
  :init
  (setq-default olivetti-body-width 90)
  (setq olivetti-style 'fancy)
  :hook (olivetti-mode-on . (lambda ()
                              (visual-line-mode 1)
                              (display-line-numbers-mode -1))))

;;; 按键提示：按下前缀键后稍等，会列出可用的后续按键
(if (fboundp 'which-key-mode)
    (add-hook 'after-init-hook #'which-key-mode)
  (use-package which-key :hook (after-init . which-key-mode)))
(setq which-key-idle-delay 0.6)

(provide 'core-ui)
;;; core-ui.el ends here
