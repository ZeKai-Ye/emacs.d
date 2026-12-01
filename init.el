;;; init.el --- Load the full configuration -*- lexical-binding: t -*-
;;; Commentary:

;; This file bootstraps the configuration, which is divided into
;; a number of other files.

;;; Code:

;; Produce backtraces when errors occur: can be helpful to diagnose startup issues
;;(setq debug-on-error t)

;; [startup-trim] 已去掉 Emacs 版本自检（本机固定用 Emacs 31）

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))
(require 'init-benchmarking) ;; Measure startup time

(defconst *spell-check-support-enabled* nil) ;; Enable with t if you prefer
(defconst *is-a-mac* (eq system-type 'darwin))

;; === nga-reader ===
(add-to-list 'load-path "E:/opencode-playfield/projects/nga-reader/lisp")
(require 'nga-reader)
(keymap-set global-map "C-c g" #'nga-reader)

;; === obfuscate-toggle ===
;; 一键把当前缓冲区文字显示成希腊/西里尔字母乱码（原文不动、光标 1:1、可编辑）。
;; 只在文本编辑缓冲区生效：Dired / REPL(comint) / eshell / term / 帮助等一律拒绝。
;; 注：C-c o 已被 init-org 的 org 前缀映射占用；C-c C-z 在 emacs-lisp-mode /
;; ielm / tuareg / sql 里被这些模式自己的本地键覆盖（那些模式里用 M-x obo-toggle）。
(add-to-list 'load-path "E:/opencode-playfield/projects/obfuscate-toggle")
(setq obo-key "C-c C-z")
(require 'obfuscate-toggle)
(keymap-set global-map "C-c C-z" #'obo-toggle)

;; === dengxian-font ===
;; 把中文（CJK）字体统一成等线（DengXian）：汉字、中文标点、全角符号走等线，英文保持原样。
(add-to-list 'load-path "E:/opencode-playfield/projects/dengxian-font")
(require 'dengxian-font)
;; 放到 init 末尾之后再启用，免得被后面的主题/字体设置覆盖；终端 frame 由终端决定字体，跳过。
(add-hook 'after-init-hook
          (lambda ()
            (when (display-graphic-p) (dengxian-font-mode 1))))
(add-hook 'server-after-make-frame-functions
          (lambda ()
            (when (display-graphic-p) (dengxian-font-mode 1))))
;; Adjust garbage collection threshold for early startup (see use of gcmh below)
(setq gc-cons-threshold (* 128 1024 1024))


;; Process performance tuning

(setq read-process-output-max (* 4 1024 1024))
(setq process-adaptive-read-buffering nil)


;; Bootstrap config


(setq custom-file (locate-user-emacs-file "custom.el"))
(require 'init-utils)
(require 'init-site-lisp) ;; Must come before elpa, as it may provide package.el
;; Calls (package-initialize)
(require 'init-elpa)      ;; Machinery for installing required packages
(require 'init-exec-path) ;; Set up $PATH


;; General performance tuning
(when (require-package 'gcmh)
  (setq gcmh-high-cons-threshold (* 128 1024 1024))
  (add-hook 'after-init-hook (lambda ()
                               (gcmh-mode)
                               (diminish 'gcmh-mode))))

(setq jit-lock-defer-time 0)


;; Allow users to provide an optional "init-preload-local.el"
(require 'init-preload-local nil t)

;; Load configs for specific features and modes
(require-package 'diminish)
(maybe-require-package 'scratch)
(require-package 'command-log-mode)

(require 'init-frame-hooks)
(require 'init-xterm)
(require 'init-themes)
(require 'init-osx-keys)
(require 'init-gui-frames)
(require 'init-dired)
(require 'init-isearch)
(require 'init-grep)
(require 'init-uniquify)
(require 'init-ibuffer)
(require 'init-flymake)
(require 'init-eglot)

(require 'init-recentf)
(require 'init-minibuffer)
(require 'init-hippie-expand)
(require 'init-corfu)
(require 'init-windows)
(require 'init-sessions)
(require 'init-mmm)

(require 'init-editing-utils)
(require 'init-whitespace)

(require 'init-vc)
;; [startup-trim] (require 'init-darcs)
(require 'init-git)
(require 'init-github)

(require 'init-projectile)

(require 'init-compile)
;; [startup-trim] (require 'init-crontab)
;; [startup-trim] (require 'init-textile)
(require 'init-markdown)
(require 'init-csv)
;; [startup-trim] (require 'init-erlang)
(require 'init-javascript)
;; [startup-trim] (require 'init-php)
(require 'init-org)
(require 'init-nxml)
(require 'init-html)
(require 'init-css)
;; [startup-trim] (require 'init-haml)
(require 'init-http)
(require 'init-python)
(require 'init-c)          ;; C/C++: clangd 补全、跳转、文档提示
;; [startup-trim] (require 'init-haskell)
;; [startup-trim] (require 'init-elm)
;; [startup-trim] (require 'init-purescript)
;; [startup-trim] (require 'init-ruby)
;; [startup-trim] (require 'init-rails)
(require 'init-sql)
;; [startup-trim] (require 'init-ocaml)
;; [startup-trim] (require 'init-j)
;; [startup-trim] (require 'init-nim)
(require 'init-rust)
(require 'init-toml)
(require 'init-yaml)
(require 'init-docker)
;; [startup-trim] (require 'init-terraform)
;; [startup-trim] (require 'init-nix)
;; [startup-trim] (maybe-require-package 'nginx-mode)
;; [startup-trim] (maybe-require-package 'just-mode)
;; [startup-trim] (when (maybe-require-package 'just-ts-mode)
;; [startup-trim]   ;; Undo overly-optimistic autoloading, so that things still work in
;; [startup-trim]   ;; Emacs 29 without treesitter
;; [startup-trim]   (sanityinc/remove-auto-mode  'just-ts-mode))
;; [startup-trim] (maybe-require-package 'justl)

(require 'init-paredit)
(require 'init-lisp)
;; [startup-trim] (require 'init-sly)
;; [startup-trim] (require 'init-clojure)
;; [startup-trim] (require 'init-clojure-cider)

(when *spell-check-support-enabled*
  (require 'init-spelling))

(require 'init-misc)

(require 'init-folding)
;; [startup-trim] (require 'init-dash)

;; [startup-trim] (require 'init-ledger)
(require 'init-go)
(require 'init-lua)
;; [startup-trim] (require 'init-uiua)
;; [startup-trim] (require 'init-zig)
(require 'init-terminals)

;; Extra packages which don't require any configuration

(require-package 'sudo-edit)
(maybe-require-package 'gnuplot)
(require-package 'htmlize)
(when *is-a-mac*
  (require-package 'osx-location))
(maybe-require-package 'dotenv-mode)
(maybe-require-package 'shfmt)

;; [startup-trim] (when (maybe-require-package 'uptimes)
;; [startup-trim]   (setq-default uptimes-keep-count 200)
;; [startup-trim]   (add-hook 'after-init-hook (lambda () (require 'uptimes))))

(when (fboundp 'global-eldoc-mode)
  (add-hook 'after-init-hook 'global-eldoc-mode))

(require 'init-direnv)

(when (and (require 'treesit nil t)
           (fboundp 'treesit-available-p)
           (treesit-available-p))
  (require 'init-treesitter))



;; Allow access from emacsclient
(add-hook 'after-init-hook
          (lambda ()
            (require 'server)
            (unless (server-running-p)
              (server-start))))

;; Variables configured via the interactive 'customize' interface
(when (file-exists-p custom-file)
  (load custom-file))

;; Locales (setting them earlier in this file doesn't work in X)
(require 'init-locales)

;; Allow users to provide an optional "init-local" containing personal settings
(require 'init-local nil t)

(provide 'init)

;; Local Variables:
;; coding: utf-8
;; no-byte-compile: t
;; End:
;;; init.el ends here
