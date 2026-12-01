;;; init-c.el --- C/C++: completion, navigation and docs via clangd -*- lexical-binding: t -*-
;;; Commentary:

;; C/C++ 支持，核心是 clangd（通过内置的 eglot 接入）：
;;   - 自动补全：输入 2 个字符后弹出 corfu 候选框，候选旁边显示函数文档
;;   - 函数跳转：M-. 跳到定义，M-, 跳回，C-c r u 查所有引用
;;   - 注释/签名提示：光标停在函数上时，底部显示签名和注释；C-c r d 打开完整文档
;;   - 参数名内联提示（inlay hints）、实时报错（flymake）
;;
;; 一切都在第一次打开 C/C++ 文件时才加载，不影响 Emacs 启动速度。
;;
;; 快捷键（C/C++ 缓冲区内）：
;;   M-.  跳到定义           M-,  跳回去          C-c r u  查找所有引用
;;   C-c r d  完整文档        C-c r r  重命名       C-c r a  代码修复/动作
;;   C-c r f  格式化          C-c r i  跳到实现     C-c r h  调用关系
;;   C-c r s  搜索符号        C-c r o  头文件/源文件切换
;;   F5  编译并运行当前文件（没有 Makefile/CMake 时）  F6 重新编译
;;
;; 没有 compile_commands.json 的多文件项目，可以 M-x zk/c-create-compile-flags
;; 生成 compile_flags.txt，告诉 clangd 用哪个标准、去哪找头文件。

;;; Code:

(require 'cl-lib)


;;; 缩进风格：4 空格，不用 Tab

(setq c-ts-mode-indent-offset 4
      c-ts-mode-indent-style 'k&r)

(with-eval-after-load 'cc-vars
  ;; stroustrup = K&R 括号风格 + 4 空格缩进，C 和 C++ 都适用
  (setf (alist-get 'other c-default-style) "stroustrup"))


;;; 找 clangd：PATH -> MSYS2 -> LLVM -> Visual Studio 自带的 LLVM

(defvar zk/clangd-candidates
  '("C:/msys64/clang64/bin/clangd.exe"
    "C:/msys64/ucrt64/bin/clangd.exe"
    "C:/msys64/mingw64/bin/clangd.exe"
    "C:/Program Files/LLVM/bin/clangd.exe")
  "Places to look for clangd when it is not on PATH.")

(defvar zk/clangd--path 'unset
  "Cached location of clangd; `unset' until first looked up.")

(defun zk/clangd-program ()
  "Return the path to clangd, or nil if it cannot be found."
  (when (eq zk/clangd--path 'unset)
    (setq zk/clangd--path
          (or (executable-find "clangd")
              (cl-find-if #'file-executable-p
                          (append zk/clangd-candidates
                                  (file-expand-wildcards
                                   "C:/Program Files*/Microsoft Visual Studio/*/*/VC/Tools/Llvm/x64/bin/clangd.exe"))))))
  zk/clangd--path)

(defvar zk/clangd--warned nil)

(defun zk/c-eglot-ensure ()
  "Start clangd for this buffer, or explain once how to install it."
  (cond
   ((zk/clangd-program) (eglot-ensure))
   ((not zk/clangd--warned)
    (setq zk/clangd--warned t)
    (message "[C/C++] 没找到 clangd，补全/跳转不可用。%s"
             (if (eq system-type 'windows-nt)
                 "在 MSYS2 CLANG64 终端运行：pacman -S mingw-w64-clang-x86_64-clang-tools-extra"
               "Debian/Ubuntu/Mint 上运行：sudo apt install clangd")))))

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               `((c-mode c-ts-mode c++-mode c++-ts-mode)
                 . ,(lambda (&rest _)
                      (list (or (zk/clangd-program) "clangd")
                            "--background-index"        ; 后台索引整个项目，跳转/引用更全
                            "--clang-tidy"              ; 额外的代码检查
                            "--completion-style=detailed" ; 重载函数分开列出
                            "--function-arg-placeholders" ; 补全函数时带参数占位
                            "--header-insertion=never"  ; 补全时不自动插 #include
                            "--pch-storage=memory"
                            (if (eq system-type 'windows-nt)
                                "--query-driver=C:/msys64/**/bin/*"
                              "--query-driver=/usr/bin/*")
                            "-j=4"))))
  ;; 不记录 LSP 通信日志，减少卡顿
  (setq eglot-events-buffer-config '(:size 0 :format full))
  (setq eglot-autoshutdown t)

  (let ((map eglot-mode-map))
    (define-key map (kbd "C-c r r") #'eglot-rename)
    (define-key map (kbd "C-c r a") #'eglot-code-actions)
    (define-key map (kbd "C-c r f") #'eglot-format)
    (define-key map (kbd "C-c r i") #'eglot-find-implementation)
    (define-key map (kbd "C-c r u") #'xref-find-references)
    (define-key map (kbd "C-c r d") #'eldoc-doc-buffer)
    (when (fboundp 'eglot-show-call-hierarchy)
      (define-key map (kbd "C-c r h") #'eglot-show-call-hierarchy))
    (when (fboundp 'consult-eglot-symbols)
      (define-key map (kbd "C-c r s") #'consult-eglot-symbols))))

(dolist (hook '(c-mode-hook c++-mode-hook c-ts-mode-hook c++-ts-mode-hook))
  (add-hook hook #'zk/c-eglot-ensure))


;;; 补全弹得更快一点，文档浮窗出得更快一点

(with-eval-after-load 'corfu-popupinfo
  (setq corfu-popupinfo-delay '(0.4 . 0.2)))


;;; 单文件编译运行：没有构建系统时，F5 直接 gcc/g++ 编译并运行

(defun zk/c-set-compile-command ()
  "Set a sensible `compile-command' for a standalone C/C++ file."
  (when-let* ((file buffer-file-name))
    (unless (cl-some (lambda (f) (locate-dominating-file file f))
                     '("Makefile" "makefile" "CMakeLists.txt" "meson.build"))
      (let* ((cpp (memq major-mode '(c++-mode c++-ts-mode)))
             (src (file-name-nondirectory file))
             (base (file-name-sans-extension src))
             (win (eq system-type 'windows-nt))
             (exe (if win (concat base ".exe") base)))
        (setq-local compile-command
                    (format "%s %s -g -Wall -Wextra %s -o %s && %s"
                            (if cpp "g++" "gcc")
                            (if cpp "-std=c++20" "-std=c17")
                            (shell-quote-argument src)
                            (shell-quote-argument exe)
                            (if win (concat ".\\" exe) (concat "./" exe))))))))

(defun zk/c-setup ()
  "Buffer-local settings for C and C++ buffers."
  (setq-local indent-tabs-mode nil)
  (setq-local corfu-auto-prefix 2)
  (setq-local corfu-auto-delay 0.1)
  (zk/c-set-compile-command)
  (local-set-key (kbd "C-c r o") #'ff-find-other-file)
  (local-set-key (kbd "<f5>") #'compile))

(add-hook 'c-mode-common-hook #'zk/c-setup)
(add-hook 'c-ts-base-mode-hook #'zk/c-setup)


;;; 给没有 compile_commands.json 的项目生成 compile_flags.txt

(defun zk/c-create-compile-flags (dir cpp)
  "Write a compile_flags.txt for clangd into DIR.
With CPP non-nil use C++20 flags, otherwise C17."
  (interactive
   (list (read-directory-name "项目根目录: "
                              (or (and (fboundp 'project-current)
                                       (project-current)
                                       (project-root (project-current)))
                                  default-directory))
         (y-or-n-p "C++ 项目？（n = C）")))
  (let ((file (expand-file-name "compile_flags.txt" dir)))
    (when (or (not (file-exists-p file))
              (y-or-n-p "compile_flags.txt 已存在，覆盖？"))
      (with-temp-file file
        (insert (if cpp "-std=c++20\n-xc++\n" "-std=c17\n-xc\n")
                "-Wall\n-Wextra\n-Iinclude\n-I.\n"))
      (message "已写入 %s，重新打开文件或 M-x eglot-reconnect 生效" file))))


(provide 'init-c)
;;; init-c.el ends here
