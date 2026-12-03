;;; tool-xv6.el --- xv6 实验（MIT 6.1810）工作流 -*- lexical-binding: t -*-
;;; Commentary:
;; 在 xv6 项目里（根目录有 kernel/riscv.h）自动开启 zk/xv6-mode，快捷键前缀 C-c x：
;;   C-c x q   启动 xv6（make qemu），在终端窗口里和 xv6 的 shell 交互
;;   C-c x d   调试内核：单核启动 qemu-gdb，再用 gdb 连上去（多窗口：源码、变量、栈、断点）
;;   C-c x t   评分：make grade（结果在编译窗口，M-g n 跳到失败处）
;;   C-c x k   关掉正在运行的 xv6
;;   C-c x c   重新生成 compile_commands.json（换 lab 分支后做一次，跳转才准）
;;   C-c x b   打开 xv6 讲义（book-riscv-rev*.pdf，放在 ~/code/ 或项目根目录即可）
;; xv6 里的退出方法：在 qemu 终端里按 C-a 然后 x。
;;
;; 依赖：sudo apt install gdb-multiarch qemu-system-misc gcc-riscv64-linux-gnu \
;;                         binutils-riscv64-linux-gnu bear
;; gdb 需要允许加载项目里的 .gdbinit：~/.gdbinit 里加一行
;;   add-auto-load-safe-path ~/code
;;; Code:

(require 'cl-lib)

(defun zk/xv6-root ()
  "当前文件所在的 xv6 项目根目录，不是 xv6 项目返回 nil。"
  (when-let* ((dir (locate-dominating-file default-directory "kernel/riscv.h")))
    (file-name-as-directory (expand-file-name dir))))

(defun zk/xv6--require-root ()
  (or (zk/xv6-root) (user-error "这里不是 xv6 项目（找不到 kernel/riscv.h）")))

(defun zk/xv6--term (name command root)
  "在 ROOT 下开一个名为 NAME 的 vterm 运行 COMMAND；已存在就切过去。"
  (require 'vterm)
  (let ((buf (get-buffer name)))
    (if (and buf (get-buffer-process buf))
        (pop-to-buffer buf)
      (when buf (kill-buffer buf))
      (let ((default-directory root)
            (vterm-shell (format "bash -c %s"
                                 (shell-quote-argument
                                  (concat command "; echo; echo '[xv6 已退出，按任意键关闭]'; read -n 1")))))
        (vterm-other-window name)))))

(defun zk/xv6-qemu ()
  "启动 xv6（make qemu）。"
  (interactive)
  (zk/xv6--term "*xv6 qemu*" "make qemu" (zk/xv6--require-root)))

(defun zk/xv6-debug ()
  "单核启动 make qemu-gdb，然后用 gdb-multiarch 连上内核调试。"
  (interactive)
  (let ((root (zk/xv6--require-root)))
    (zk/xv6--term "*xv6 qemu-gdb*" "make CPUS=1 qemu-gdb" root)
    ;; 等 qemu 编译并启动好、开始监听端口
    (run-with-timer
     3 nil
     (lambda ()
       (let ((default-directory root))
         (gdb (format "%s -i=mi kernel/kernel"
                      (if (executable-find "gdb-multiarch") "gdb-multiarch" "gdb"))))))
    (message "正在启动 qemu-gdb，3 秒后连接 gdb；在 gdb 里 b 函数名 设断点，c 继续")))

(defun zk/xv6-grade ()
  "运行 make grade。"
  (interactive)
  (let ((default-directory (zk/xv6--require-root)))
    (compilation-start "make grade" nil (lambda (_) "*xv6 grade*"))))

(defun zk/xv6-kill ()
  "关掉正在运行的 xv6（qemu）和对应的 gdb。"
  (interactive)
  (dolist (name '("*xv6 qemu*" "*xv6 qemu-gdb*"))
    (when-let* ((buf (get-buffer name)))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer buf))))
  (when-let* ((gdb-buf (cl-find-if (lambda (b) (string-prefix-p "*gud-kernel" (buffer-name b)))
                                   (buffer-list))))
    (let ((kill-buffer-query-functions nil))
      (kill-buffer gdb-buf)))
  (message "xv6 已关闭"))

(defun zk/xv6-book ()
  "打开 xv6 讲义 PDF。"
  (interactive)
  (let* ((root (zk/xv6--require-root))
         (pdf (car (append (file-expand-wildcards (expand-file-name "book-riscv*.pdf" root))
                           (file-expand-wildcards (expand-file-name "~/code/book-riscv*.pdf"))))))
    (if pdf
        (find-file-other-window pdf)
      (browse-url "https://pdos.csail.mit.edu/6.1810/2025/xv6/book-riscv-rev5.pdf"))))

(defvar zk/xv6-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c x q") #'zk/xv6-qemu)
    (define-key map (kbd "C-c x d") #'zk/xv6-debug)
    (define-key map (kbd "C-c x t") #'zk/xv6-grade)
    (define-key map (kbd "C-c x k") #'zk/xv6-kill)
    (define-key map (kbd "C-c x c") #'zk/c-create-compile-commands)
    (define-key map (kbd "C-c x b") #'zk/xv6-book)
    map))

(define-minor-mode zk/xv6-mode
  "xv6 实验的快捷键（C-c x 前缀）。"
  :lighter " xv6"
  :keymap zk/xv6-mode-map
  (when zk/xv6-mode
    ;; F5：编译内核和文件系统镜像（不启动），用来快速检查编译错误
    (setq-local compile-command "make kernel/kernel fs.img")))

(defun zk/xv6-maybe-enable ()
  (when (and (or buffer-file-name (derived-mode-p 'dired-mode)) (zk/xv6-root))
    (zk/xv6-mode 1)))

(dolist (hook '(c-mode-hook c-ts-mode-hook asm-mode-hook makefile-mode-hook
                makefile-gmake-mode-hook dired-mode-hook))
  (add-hook hook #'zk/xv6-maybe-enable))

(provide 'tool-xv6)
;;; tool-xv6.el ends here
