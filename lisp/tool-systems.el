;;; tool-systems.el --- 系统 / OS 学习工具 -*- lexical-binding: t -*-
;;; Commentary:
;;   C-c s m   查 man 手册（系统调用、C 库函数：fork、mmap、pthread_create…）
;;   C-c s a   rmsbolt：边写 C 代码边看编译出的汇编（像 Compiler Explorer）
;;             在汇编窗口里，光标所在行会对应高亮源码，反之亦然
;;   C-c s h   查看十六进制（hexl-mode，看二进制文件、ELF 头）
;;   C-c t     终端（vterm），C-x p t 在项目根目录开终端
;; 远程主机 / 虚拟机：C-x C-f /ssh:用户@主机:/路径  直接编辑远程文件（TRAMP），
;;   在远程文件里 F5 编译、M-x gdb 也会在远程机器上执行。
;;; Code:

;;; man 手册
(use-package man
  :ensure nil
  :bind ("C-c s m" . man)
  :init
  (setq Man-notify-method 'aggressive   ; 打开后直接跳过去
        Man-width-max 100))

;;; 汇编查看
(use-package rmsbolt
  :bind ("C-c s a" . rmsbolt)
  :init
  (setq rmsbolt-asm-format "intel"      ; Intel 语法（课本多用 AT&T 的话改成 "att"）
        rmsbolt-demangle t))

;;; 十六进制
(global-set-key (kbd "C-c s h") #'hexl-find-file)

;;; TRAMP：远程编辑
(use-package tramp
  :ensure nil
  :init
  (setq tramp-default-method "ssh"
        remote-file-name-inhibit-cache nil
        tramp-verbose 1)
  :config
  ;; 远程目录不做 vc 检测，打开更快
  (setq vc-ignore-dir-regexp
        (format "%s\\|%s" vc-ignore-dir-regexp tramp-file-name-regexp))
  ;; 远程主机上用登录 shell 的 PATH（能找到 ~/.local/bin 里的 clangd 等）
  (add-to-list 'tramp-remote-path 'tramp-own-remote-path))

;;; 汇编、链接脚本、Makefile 的小改进
(add-to-list 'auto-mode-alist '("\\.\\(?:S\\|s\\|asm\\)\\'" . asm-mode))
(add-to-list 'auto-mode-alist '("\\.ld\\'" . ld-script-mode))
(add-hook 'makefile-mode-hook (lambda () (setq-local indent-tabs-mode t)))

(provide 'tool-systems)
;;; tool-systems.el ends here
