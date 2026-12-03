;;; core-defaults.el --- 编码、备份、历史与通用行为 -*- lexical-binding: t -*-
;;; Commentary:
;; 不依赖第三方包的基础设置。
;;; Code:

;;; 编码：一律 UTF-8，Unix 换行
(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8-unix)
(setq-default buffer-file-coding-system 'utf-8-unix)
(setq locale-coding-system 'utf-8)

;;; 个人信息
(setq user-full-name "Zekai Ye")

;;; 文件：备份、自动保存集中存放，不在项目里留下 foo~ 和 #foo#
(let ((backup-dir (expand-file-name "var/backups/" user-emacs-directory))
      (auto-save-dir (expand-file-name "var/auto-save/" user-emacs-directory)))
  (make-directory backup-dir t)
  (make-directory auto-save-dir t)
  (setq backup-directory-alist `(("." . ,backup-dir))
        auto-save-file-name-transforms `((".*" ,auto-save-dir t))
        auto-save-list-file-prefix (expand-file-name ".saves-" auto-save-dir)
        backup-by-copying t
        version-control t
        delete-old-versions t
        kept-new-versions 5
        kept-old-versions 2
        create-lockfiles nil))

;; 外部程序改了文件（git 切分支等）时自动刷新
(setq global-auto-revert-non-file-buffers t
      auto-revert-verbose nil)
(add-hook 'after-init-hook #'global-auto-revert-mode)

;;; 记住状态：最近文件、minibuffer 历史、光标位置
;; 不再用 desktop（启动后逐个恢复文件会卡），需要时用 C-x b / recentf 打开。
(setq recentf-max-saved-items 300
      recentf-auto-cleanup 'never
      recentf-exclude (list "/tmp/" "/ssh:" "/sudo:" "COMMIT_EDITMSG\\'"
                            (expand-file-name "elpa" user-emacs-directory)))
(add-hook 'after-init-hook #'recentf-mode)

(setq history-length 500
      history-delete-duplicates t
      savehist-additional-variables '(search-ring regexp-search-ring kill-ring)
      savehist-coding-system 'utf-8-emacs)
(add-hook 'after-init-hook #'savehist-mode)
(add-hook 'after-init-hook #'save-place-mode)

;;; 通用行为
(setq ring-bell-function #'ignore
      use-short-answers t                 ; y/n 代替 yes/no
      confirm-kill-processes nil
      kill-do-not-save-duplicates t
      save-interprogram-paste-before-kill t
      sentence-end-double-space nil
      require-final-newline t
      vc-follow-symlinks t
      large-file-warning-threshold (* 50 1024 1024)
      read-process-output-max (* 1024 1024) ; LSP 通信更快
      process-adaptive-read-buffering nil
      enable-recursive-minibuffers t
      echo-keystrokes 0.1)

(setq-default indent-tabs-mode nil
              tab-width 4
              fill-column 90
              truncate-lines nil)

;; 中文按字断行
(setq word-wrap-by-category t)

;;; 性能：长行、双向文字
(setq-default bidi-display-reordering 'left-to-right
              bidi-paragraph-direction 'left-to-right)
(setq bidi-inhibit-bpa t
      fast-but-imprecise-scrolling t
      redisplay-skip-fontification-on-input t)
(add-hook 'after-init-hook #'global-so-long-mode)

;;; 滚动
(setq scroll-conservatively 101
      scroll-margin 2
      mouse-wheel-scroll-amount '(2 ((shift) . hscroll))
      mouse-wheel-progressive-speed nil)
(when (fboundp 'pixel-scroll-precision-mode)
  (add-hook 'after-init-hook #'pixel-scroll-precision-mode))

;;; 浏览器：WSL 下用 Windows 的默认浏览器打开链接
(when zk/wsl-p
  (setq browse-url-browser-function
        (lambda (url &rest _) (zk/open-externally url))))

;;; 服务器：让 emacsclient 能连上（git commit、终端里 e 文件 等）
(add-hook 'after-init-hook
          (lambda ()
            (require 'server)
            (unless (server-running-p) (server-start))))

;;; 有用的内置小功能
(add-hook 'after-init-hook #'delete-selection-mode)  ; 选中后输入直接替换
(add-hook 'after-init-hook #'winner-mode)            ; C-c ←/→ 撤销窗口布局变化
(add-hook 'prog-mode-hook #'electric-pair-local-mode)
(add-hook 'prog-mode-hook #'show-paren-local-mode)

(provide 'core-defaults)
;;; core-defaults.el ends here
