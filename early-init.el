;;; early-init.el --- 启动前的优化 -*- lexical-binding: t -*-
;;; Commentary:
;; 这里只放"越早越好"的东西：GC、文件名处理器、frame 外观、包激活方式。
;; 适用于 Emacs 29+，WSL / Linux Mint / 原生 Windows 通用。
;;; Code:

;;; 启动期间暂停 GC，启动后恢复到合理值
(setq gc-cons-threshold most-positive-fixnum
      gc-cons-percentage 0.6)
(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold (* 64 1024 1024)
                  gc-cons-percentage 0.1)))

;;; 启动期间跳过文件名处理器（tramp、压缩文件等），并少查一种 .gz 后缀
(let ((handlers file-name-handler-alist)
      (suffixes load-file-rep-suffixes))
  (setq file-name-handler-alist nil
        load-file-rep-suffixes '(""))
  (add-hook 'emacs-startup-hook
            (lambda ()
              (setq file-name-handler-alist
                    (delete-dups (append file-name-handler-alist handlers))
                    load-file-rep-suffixes suffixes))
            101))

;;; 包：由 init.el 里的 core-packages 统一初始化；用 quickstart 合并 autoload
(setq package-enable-at-startup nil
      package-quickstart t)

;;; 原生编译：静默，不弹警告窗口
(setq native-comp-async-report-warnings-errors 'silent
      native-comp-jit-compilation t)

;;; Frame：创建之前就去掉工具栏/菜单栏/滚动条，避免闪烁
(push '(menu-bar-lines . 0) default-frame-alist)
(push '(tool-bar-lines . 0) default-frame-alist)
(push '(vertical-scroll-bars) default-frame-alist)
(push '(background-color . "#1e1e1e") default-frame-alist) ; 主题加载前先用深色，避免白屏一闪
(push '(foreground-color . "#d4d4d4") default-frame-alist)
(setq frame-inhibit-implied-resize t
      frame-resize-pixelwise t
      inhibit-startup-screen t
      inhibit-startup-echo-area-message user-login-name
      initial-scratch-message nil
      use-dialog-box nil)

;;; WSLg：鼠标指针大小。Windows 缩放 200% 时，WSLg 里的指针会被放大两次，显得特别大。
;; 必须在第一个窗口创建前设置；想调大调小，在 ~/.profile 里 export XCURSOR_SIZE=数字
(when (and (eq system-type 'gnu/linux) (getenv "WSL_DISTRO_NAME"))
  (unless (getenv "XCURSOR_SIZE") (setenv "XCURSOR_SIZE" "24"))
  (unless (getenv "XCURSOR_THEME") (setenv "XCURSOR_THEME" "Adwaita")))

;;; 原生 Windows 的性能参数（WSL / Linux 下不会生效）
(when (eq system-type 'windows-nt)
  (setq inhibit-compacting-font-caches t
        w32-pipe-read-delay 0
        w32-pipe-buffer-size (* 64 1024)))

;;; 启动性能分析：EMACS_PROFILE_STARTUP=1 emacs 启动时生效
;; 30 秒后把各模块实际耗时和 CPU 采样写到 ~/.emacs.d/startup-profile.txt
(when (getenv "EMACS_PROFILE_STARTUP")
  (require 'profiler)
  (require 'seq)
  (profiler-start 'cpu)
  (run-with-timer
   30 nil
   (lambda ()
     (let ((file (expand-file-name "startup-profile.txt" user-emacs-directory)))
       (profiler-report)
       (with-temp-file file
         (insert (format "emacs-init-time: %s\n\n" (emacs-init-time)))
         (when (boundp 'zk/require-times)
           (insert "==== require 实际耗时 (ms) ====\n")
           (dolist (r (seq-take (sort (copy-sequence zk/require-times)
                                      (lambda (a b) (> (cdr a) (cdr b))))
                                40))
             (insert (format "%10.1f  %s\n" (cdr r) (car r)))))
         (insert "\n==== *Messages* ====\n"
                 (with-current-buffer "*Messages*"
                   (buffer-substring-no-properties (point-min) (point-max)))))
       (profiler-stop)
       (message "启动报告已写入 %s" file)))))

(provide 'early-init)
;;; early-init.el ends here
