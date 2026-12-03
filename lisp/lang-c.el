;;; lang-c.el --- C/C++：clangd、编译运行、调试 -*- lexical-binding: t -*-
;;; Commentary:
;; 依赖（Ubuntu / Mint）：sudo apt install build-essential clangd clang-format gdb cmake bear
;; 代码风格：默认 Linux 内核风格（Tab，宽 8）；xv6 项目自动用 2 空格。
;;
;; 写代码：
;;   补全自动弹出，候选旁显示文档；停在符号上时底部显示函数签名
;;   M-.  跳到定义      M-,  跳回      M-?  查所有引用
;;   C-c r r  重命名    C-c r a  代码动作（自动修复等）   C-c r f  格式化
;;   C-c r o  头文件/源文件切换      C-c r d  打开完整文档
;;   C-c r c  生成 compile_commands.json（多文件项目跨文件跳转需要它；
;;            Makefile / autotools 项目用 bear 记录真实编译命令）
;;   M-g f    列出所有报错           C-c D    查 devdocs 文档
;; 编译运行：
;;   F5   编译并运行（没有 Makefile/CMake 时自动带上同目录的其他源文件）
;;   F6   重新编译          M-g n / M-g p  跳到下/上一个编译错误
;; 调试（gdb）：
;;   C-c r g  启动 gdb（多窗口布局：源码、变量、栈、断点）
;;   gdb 里：b 设断点  r 运行  n 下一行  s 进入函数  p 变量 打印  c 继续
;;; Code:

(require 'cl-lib)

;;; eglot + clangd
(use-package eglot
  :ensure nil
  :hook ((c-mode c++-mode c-ts-mode c++-ts-mode) . zk/c-eglot-ensure)
  :bind (:map eglot-mode-map
              ("C-c r r" . eglot-rename)
              ("C-c r a" . eglot-code-actions)
              ("C-c r f" . eglot-format)
              ("C-c r i" . eglot-find-implementation)
              ("C-c r d" . eldoc-doc-buffer))
  :init
  (setq eglot-autoshutdown t
        eglot-sync-connect nil
        eglot-extend-to-xref t
        eglot-events-buffer-config '(:size 0 :format full))
  :config
  (add-to-list 'eglot-server-programs
               '((c-mode c++-mode c-ts-mode c++-ts-mode)
                 . ("clangd"
                    "--background-index"
                    "--background-index-priority=low"
                    "--clang-tidy"
                    "--completion-style=detailed"
                    "--function-arg-placeholders"
                    "--header-insertion=never"
                    "--pch-storage=memory"
                    ;; 让 clangd 能从交叉编译器（xv6 用的 riscv64 gcc）拿到系统头文件
                    "--query-driver=/usr/bin/*gcc*,/usr/bin/*g++*,/usr/bin/riscv64-linux-gnu-*"
                    "-j=2"))))

(defun zk/c-eglot-ensure ()
  "有 clangd 就启动，没有就提示一次怎么装。"
  (if (executable-find "clangd")
      (zk/call-when-shown #'eglot-ensure) ; 后台打开的文件不启动 clangd
    (unless (get 'zk/c-eglot-ensure 'warned)
      (put 'zk/c-eglot-ensure 'warned t)
      (message "[C/C++] 没找到 clangd：sudo apt install clangd"))))

;;; 代码风格：默认 Linux 内核风格（Tab 缩进，宽 8），和 erofs-utils 等内核相关项目一致。
;; 个别项目自动用它自己的风格（见下面的 `zk/c-project-styles'），比如 xv6 是 2 空格。
;; 项目里有 .clang-format 时，C-c r f 按它格式化。
(setq c-default-style '((java-mode . "java") (awk-mode . "awk") (other . "linux")))

(defvar zk/c-project-styles
  '(("kernel/riscv.h" . (:offset 2 :tabs nil))   ; xv6
    (".clang-format"  . nil))                     ; 有 .clang-format 的项目：保持默认，交给格式化
  "项目标志文件 → 缩进风格。第一个匹配上的生效；nil 表示用默认的内核风格。")

(defun zk/c-apply-style ()
  "按所在项目设置缩进：默认内核风格，匹配 `zk/c-project-styles' 的项目用它自己的。"
  (let* ((match (and buffer-file-name
                     (cl-find-if (lambda (e) (locate-dominating-file buffer-file-name (car e)))
                                 zk/c-project-styles)))
         (style (cdr match))
         (offset (or (plist-get style :offset) 8))
         (tabs (if style (plist-get style :tabs) t)))
    (setq-local c-basic-offset offset
                c-ts-mode-indent-offset offset
                indent-tabs-mode tabs
                tab-width 8)))

;;; tree-sitter：装好语法后自动用 c-ts-mode / c++-ts-mode（高亮更准）
;; M-x zk/treesit-install-grammars 一次性安装（需要 gcc 和 git）。
;; 语法没装或版本不兼容时，自动保持用传统的 c-mode，不会出错。
(setq treesit-language-source-alist
      '((c "https://github.com/tree-sitter/tree-sitter-c")
        (cpp "https://github.com/tree-sitter/tree-sitter-cpp")
        (cmake "https://github.com/uyha/tree-sitter-cmake")
        (bash "https://github.com/tree-sitter/tree-sitter-bash")
        (python "https://github.com/tree-sitter/tree-sitter-python")
        (json "https://github.com/tree-sitter/tree-sitter-json")
        (yaml "https://github.com/ikatyang/tree-sitter-yaml")))

(defun zk/treesit-install-grammars ()
  "安装常用语言的 tree-sitter 语法，装完重启 Emacs 生效。"
  (interactive)
  (dolist (lang (mapcar #'car treesit-language-source-alist))
    (unless (treesit-language-available-p lang)
      (condition-case err
          (treesit-install-language-grammar lang)
        (error (message "%s 安装失败：%s" lang (error-message-string err))))))
  (message "tree-sitter 语法安装完成，重启 Emacs 生效"))

(when (and (fboundp 'treesit-available-p) (treesit-available-p))
  (dolist (m '((c-mode . c-ts-mode) (c++-mode . c++-ts-mode)
               (c-or-c++-mode . c-or-c++-ts-mode)))
    (when (treesit-language-available-p
           (if (memq (car m) '(c-mode)) 'c 'cpp))
      (add-to-list 'major-mode-remap-alist m)))
  (when (treesit-language-available-p 'cmake)
    (add-to-list 'auto-mode-alist '("\\(?:CMakeLists\\.txt\\|\\.cmake\\)\\'" . cmake-ts-mode)))
  (setq c-ts-mode-indent-style 'linux))

;;; 编译
(use-package compile
  :ensure nil
  :bind ("<f6>" . recompile)
  :init
  (setq compilation-scroll-output 'first-error
        compilation-ask-about-save nil
        compilation-always-kill t
        compilation-max-output-line-length nil)
  :hook (compilation-filter . ansi-color-compilation-filter))

;;; 调试
(use-package gdb-mi
  :ensure nil
  :init
  (setq gdb-many-windows t
        gdb-show-main t
        gdb-restore-window-configuration-after-quit t))

(defun zk/c-gdb ()
  "用 gdb 调试当前文件编译出的程序（先 F5 编译，带 -g）。"
  (interactive)
  (let* ((exe (and buffer-file-name
                   (expand-file-name (file-name-base buffer-file-name)
                                     (file-name-directory buffer-file-name))))
         (prog (read-file-name "调试哪个程序: " nil exe t
                               (and exe (file-name-nondirectory exe)))))
    (gdb (format "gdb -i=mi %s" (shell-quote-argument (expand-file-name prog))))))

;;; 项目工具：找根目录、源文件、头文件目录

(defconst zk/c-source-regexp "\\.\\(?:c\\|cc\\|cpp\\|cxx\\|c\\+\\+\\)\\'"
  "匹配 C/C++ 源文件。")

(defconst zk/c-header-regexp "\\.\\(?:h\\|hh\\|hpp\\|hxx\\|h\\+\\+\\)\\'"
  "匹配 C/C++ 头文件。")

(defconst zk/c-ignored-dirs
  '(".git" ".svn" ".cache" "build" "build-clangd" "cmake-build-debug"
    "cmake-build-release" "out" "bin" "obj" "node_modules" ".vs" ".vscode")
  "扫描项目时跳过的目录名。")

(defconst zk/c-max-files 500
  "扫描项目时最多收集的文件数，防止误把整个盘当项目扫。")

(defun zk/c-project-root (&optional file)
  "返回 FILE（默认当前文件）所在的 C/C++ 项目根目录。"
  (let ((dir (file-name-directory (or file buffer-file-name default-directory))))
    (file-name-as-directory
     (expand-file-name
      (or (cl-some (lambda (marker) (locate-dominating-file dir marker))
                   '("compile_commands.json" "compile_flags.txt"
                     "CMakeLists.txt" "Makefile" "makefile" "meson.build"))
          (and (fboundp 'project-current)
               (when-let* ((pr (project-current nil dir))) (project-root pr)))
          dir)))))

(defun zk/c--scan (root regexp)
  "列出 ROOT 下匹配 REGEXP 的文件（递归，跳过 `zk/c-ignored-dirs'）。"
  (let ((files (directory-files-recursively
                root regexp nil
                (lambda (d) (not (member (file-name-nondirectory
                                          (directory-file-name d))
                                         zk/c-ignored-dirs))))))
    (when (> (length files) zk/c-max-files)
      (user-error "%s 下找到 %d 个文件，超过上限 %d，确认根目录没选错"
                  root (length files) zk/c-max-files))
    files))

(defun zk/c--include-dirs (root)
  "ROOT 下所有含头文件的目录，再加上 ROOT 和 ROOT/include。"
  (delete-dups
   (append (list (directory-file-name root))
           (let ((inc (expand-file-name "include" root)))
             (and (file-directory-p inc) (list inc)))
           (mapcar (lambda (h) (directory-file-name (file-name-directory h)))
                   (zk/c--scan root zk/c-header-regexp)))))

(defun zk/c--cpp-file-p (file)
  (not (string-match-p "\\.c\\'" file)))

(defun zk/c--defines-main-p (file)
  "FILE 里是否定义了 main 函数。"
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (re-search-forward
     "^[ \t]*\\(?:int\\|void\\|auto\\)[ \t\n]+main[ \t\n]*(" nil t)))

(defun zk/c--compiler (cpp)
  "返回 gcc/g++ 的完整路径（找不到就用裸名字）。"
  (let ((name (if cpp "g++" "gcc")))
    (or (executable-find name) name)))


;;; 生成 compile_commands.json：让 clangd 索引整个项目
;; 有了它，没打开过的 .c/.cpp 里的函数定义也能 M-. 跳过去，查引用也不会漏。
;;   - CMake 项目：调用 cmake 导出（生成目录 build-clangd/，不影响你自己的 build/）
;;   - 其他项目：扫描全部源文件，自动带上所有头文件目录的 -I
;; 新增/删除源文件后重新运行一次即可。

(defun zk/c--write-compile-commands (root)
  "为 ROOT 手动生成 compile_commands.json，返回条目数。"
  (let* ((incs (mapcar (lambda (d) (concat "-I" d)) (zk/c--include-dirs root)))
         (entries
          (mapcar
           (lambda (file)
             (let ((cpp (zk/c--cpp-file-p file)))
               (list :directory (directory-file-name root)
                     :file file
                     :arguments
                     (vconcat (list (zk/c--compiler cpp)
                                    (if cpp "-std=c++20" "-std=c17")
                                    "-Wall" "-Wextra")
                              incs
                              (list "-c" file)))))
           (zk/c--scan root zk/c-source-regexp))))
    (unless entries
      (user-error "%s 下没有找到 C/C++ 源文件" root))
    (with-temp-file (expand-file-name "compile_commands.json" root)
      (insert (json-serialize (vconcat entries)))
      (when (fboundp 'json-pretty-print-buffer)
        (json-pretty-print-buffer)))
    (length entries)))

(defun zk/c--reconnect-eglot ()
  "如果当前缓冲区连着 clangd，重连一下让它读新的编译数据库。"
  (when (and (fboundp 'eglot-current-server) (eglot-current-server))
    (eglot-reconnect (eglot-current-server))))

(defun zk/c-create-compile-commands (root)
  "为 ROOT 生成 compile_commands.json，供 clangd 索引整个项目。"
  (interactive (list (read-directory-name "项目根目录: " (zk/c-project-root))))
  (setq root (file-name-as-directory (expand-file-name root)))
  (cond
   ;; Makefile / autotools 项目（xv6、erofs-utils 等）：用 bear 记录真实的编译命令，最准确
   ((and (executable-find "bear")
         (not (file-exists-p (expand-file-name "CMakeLists.txt" root)))
         (cl-some (lambda (f) (file-exists-p (expand-file-name f root)))
                  '("Makefile" "makefile" "configure" "autogen.sh")))
    (let* ((default-directory root)
           (xv6 (file-exists-p (expand-file-name "kernel/riscv.h" root)))
           (cmd (cond
                 (xv6 "make clean && bear -- make kernel/kernel fs.img")
                 ((file-exists-p (expand-file-name "Makefile" root))
                  "bear -- make -B -j$(nproc)")
                 ((file-exists-p (expand-file-name "configure" root))
                  "./configure && bear -- make -j$(nproc)")
                 (t "./autogen.sh && ./configure && bear -- make -j$(nproc)"))))
      (compilation-start cmd nil (lambda (_) "*bear compile_commands*"))
      (message "正在用 bear 重新编译并记录编译命令，完成后 M-x eglot-reconnect")))
   ((and (file-exists-p (expand-file-name "CMakeLists.txt" root))
         (executable-find "cmake"))
      ;; CMake：必须用 Ninja / Makefiles 生成器，Visual Studio 生成器不支持导出
      (let* ((default-directory root)
             (gen (cond ((executable-find "ninja") "Ninja")
                        ((eq system-type 'windows-nt) "MinGW Makefiles")
                        (t "Unix Makefiles")))
             (cmd (format "cmake -S . -B build-clangd -G %s -DCMAKE_EXPORT_COMPILE_COMMANDS=ON && cmake -E copy_if_different build-clangd/compile_commands.json compile_commands.json"
                          (shell-quote-argument gen)))
             (buf (compilation-start cmd nil (lambda (_) "*cmake compile_commands*"))))
        (with-current-buffer buf
          (add-hook 'compilation-finish-functions
                    (lambda (_buf status)
                      (when (string-prefix-p "finished" status)
                        (message "compile_commands.json 已生成（CMake），重新打开文件或 M-x eglot-reconnect 生效")))
                    nil t))))
   (t
    (let ((n (zk/c--write-compile-commands root)))
      (zk/c--reconnect-eglot)
      (message "已为 %d 个源文件生成 %scompile_commands.json，clangd 会在后台索引整个项目"
               n (abbreviate-file-name root))))))

(defvar zk/c--hinted-roots nil)

(defun zk/c-maybe-hint-compile-commands ()
  "多文件项目里还没有编译数据库时，提示一次。"
  (when-let* ((file buffer-file-name)
              (dir (file-name-directory file)))
    (unless (or (locate-dominating-file dir "compile_commands.json")
                (member dir zk/c--hinted-roots))
      (push dir zk/c--hinted-roots)
      (when (> (length (directory-files dir nil zk/c-source-regexp t)) 1)
        (message "[C/C++] 这是多文件项目，M-x zk/c-create-compile-commands（C-c r c）后可以跨文件跳转定义")))))


;;; F5 编译运行：没有构建系统时，自动把同目录下的其他源文件一起编译链接
;; 规则：当前文件 + 同目录（及其 src/ 子目录）里所有"不含 main"的同语言源文件，
;; 所以一个文件夹里放好几道题、每个都有 main，也不会互相冲突。
;; 有 Makefile / CMake / meson 时，F5 用 compile 的默认命令（make -k），不自动改。

(defun zk/c--has-build-system-p (file)
  (cl-some (lambda (f) (locate-dominating-file file f))
           '("Makefile" "makefile" "CMakeLists.txt" "meson.build")))

(defun zk/c--link-sources (file cpp)
  "返回和 FILE 一起编译的源文件列表（FILE 在最前）。"
  (let* ((dir (file-name-directory file))
         (dirs (cl-remove-if-not #'file-directory-p
                                 (list dir (expand-file-name "src" dir))))
         (same-lang (lambda (f) (eq (zk/c--cpp-file-p f) (and cpp t))))
         (others (cl-loop for d in dirs
                          append (directory-files d t zk/c-source-regexp t))))
    (cons file
          (cl-remove-if (lambda (f)
                          (or (file-equal-p f file)
                              (not (funcall same-lang f))
                              (zk/c--defines-main-p f)))
                        (delete-dups others)))))

(defun zk/c-set-compile-command ()
  "为没有构建系统的 C/C++ 文件设置 `compile-command'（支持多文件）。"
  (when-let* ((file buffer-file-name))
    (unless (zk/c--has-build-system-p file)
      (let* ((cpp (memq major-mode '(c++-mode c++-ts-mode)))
             (dir (file-name-directory file))
             (srcs (zk/c--link-sources file cpp))
             (incs (cl-loop for d in (list dir (expand-file-name "include" dir))
                            when (file-directory-p d)
                            collect (concat "-I" (shell-quote-argument
                                                  (directory-file-name
                                                   (file-relative-name d dir))))))
             (base (file-name-base file))
             (win zk/windows-p)
             (exe (if win (concat base ".exe") base)))
        (setq-local compile-command
                    (format "%s %s -g -Wall -Wextra %s %s -o %s && %s"
                            (if cpp "g++" "gcc")
                            (if cpp "-std=c++20" "-std=c17")
                            (mapconcat #'identity incs " ")
                            (mapconcat (lambda (f)
                                         (shell-quote-argument
                                          (file-relative-name f dir)))
                                       srcs " ")
                            (shell-quote-argument exe)
                            (if win (concat ".\\" exe) (concat "./" exe))))))))

(defun zk/c-compile ()
  "重新计算编译命令（可能新增了源文件），然后编译运行。"
  (interactive)
  (zk/c-set-compile-command)
  (call-interactively #'compile))


(defun zk/c-setup ()
  "C/C++ 缓冲区的本地设置。"
  (zk/c-apply-style)
  (zk/c-set-compile-command)
  (zk/c-maybe-hint-compile-commands)
  (local-set-key (kbd "C-c r o") #'ff-find-other-file)
  (local-set-key (kbd "C-c r c") #'zk/c-create-compile-commands)
  (local-set-key (kbd "C-c r g") #'zk/c-gdb)
  (local-set-key (kbd "<f5>") #'zk/c-compile))

(add-hook 'c-mode-common-hook #'zk/c-setup)
(add-hook 'c-ts-base-mode-hook #'zk/c-setup)

(provide 'lang-c)
;;; lang-c.el ends here
