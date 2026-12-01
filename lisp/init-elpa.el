;;; init-elpa.el --- Settings and helpers for package.el -*- lexical-binding: t -*-
;;; Commentary:
;;; Code:

(require 'package)
(require 'cl-lib)


;;; Install into separate package dirs for each Emacs version, to prevent bytecode incompatibility
(setq package-user-dir
      (expand-file-name (format "elpa-%s.%s" emacs-major-version emacs-minor-version)
                        user-emacs-directory))



;;; Standard package repositories

(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
(add-to-list 'package-unsigned-archives "melpa")
;; Official MELPA Mirror, in case necessary.
;;(add-to-list 'package-archives (cons "melpa-mirror" (concat proto "://www.mirrorservice.org/sites/melpa.org/packages/")) t)

;; Allow built-in packages to be upgraded
(setq package-install-upgrade-built-in t)


;; Work-around for https://debbugs.gnu.org/cgi/bugreport.cgi?bug=34341
(when (and (version< emacs-version "26.3") (boundp 'libgnutls-version) (>= libgnutls-version 30604))
  (setq gnutls-algorithm-priority "NORMAL:-VERS-TLS1.3"))


;;; On-demand installation of packages

(defvar sanityinc/optional-package-p nil
  "Non-nil while `maybe-require-package' is trying an optional package.")

(defvar sanityinc/refreshed-during-startup nil
  "Non-nil once the package lists have been refreshed during this startup.")

(defun require-package (package &optional min-version no-refresh)
  "Install given PACKAGE, optionally requiring MIN-VERSION.
If NO-REFRESH is non-nil, the available package lists will not be
re-downloaded in order to locate PACKAGE."
  (when (stringp min-version)
    (setq min-version (version-to-list min-version)))
  (or (package-installed-p package min-version)
      (let* ((known (cdr (assoc package package-archive-contents)))
             (best (car (sort known (lambda (a b)
                                      (version-list-<= (package-desc-version b)
                                                       (package-desc-version a)))))))
        (if (and best (version-list-<= min-version (package-desc-version best)))
            (package-install best)
          (if (or no-refresh
                  ;; [startup-trim] 启动期间：可选包（maybe-require-package）缺了就跳过，
                  ;; 不为它联网；必需包缺了才刷新，而且每次启动最多刷新一次。
                  (and (not after-init-time)
                       (or sanityinc/optional-package-p
                           sanityinc/refreshed-during-startup)))
              (error "No version of %s >= %S is available" package min-version)
            (unless after-init-time
              (setq sanityinc/refreshed-during-startup t))
            (package-refresh-contents)
            (require-package package min-version t)))
        (package-installed-p package min-version))))

(defun maybe-require-package (package &optional min-version no-refresh)
  "Try to install PACKAGE, and return non-nil if successful.
In the event of failure, return nil and print a warning message.
Optionally require MIN-VERSION.  If NO-REFRESH is non-nil, the
available package lists will not be re-downloaded in order to
locate PACKAGE."
  (condition-case err
      (let ((sanityinc/optional-package-p t))
        (require-package package min-version no-refresh))
    (error
     (message "Couldn't install optional package `%s': %S" package err)
     nil)))


;;; Fire up package.el

(setq package-enable-at-startup nil)
(setq package-native-compile t)
(package-initialize)


;; package.el updates the saved version of package-selected-packages correctly only
;; after custom-file has been loaded, which is a bug. We work around this by adding
;; the required packages to package-selected-packages after startup is complete.

(defvar sanityinc/required-packages nil)

(defun sanityinc/note-selected-package (oldfun package &rest args)
  "If OLDFUN reports PACKAGE was successfully installed, note that fact.
The package name is noted by adding it to
`sanityinc/required-packages'.  This function is used as an
advice for `require-package', to which ARGS are passed."
  (let ((available (apply oldfun package args)))
    (prog1
        available
      (when available
        (add-to-list 'sanityinc/required-packages package)))))

(advice-add 'require-package :around 'sanityinc/note-selected-package)


;; Work around an issue in Emacs 29 where seq gets implicitly
;; reinstalled via the rg -> transient dependency chain, but fails to
;; reload cleanly due to not finding seq-25.el, breaking first-time
;; start-up
;; See https://debbugs.gnu.org/cgi/bugreport.cgi?bug=67025
(when (string= "29.1" emacs-version)
  (defun sanityinc/reload-previously-loaded-with-load-path-updated (orig pkg-desc)
    (let ((load-path (cons (package-desc-dir pkg-desc) load-path)))
      (funcall orig pkg-desc)))

  (advice-add 'package--reload-previously-loaded :around
              'sanityinc/reload-previously-loaded-with-load-path-updated))



;; [startup-trim] 去掉：每次启动后重写 custom.el 里的 package-selected-packages
;; (when (fboundp 'package--save-selected-packages)
;;   (require-package 'seq)
;;   (add-hook 'after-init-hook
;;             (lambda ()
;;               (package--save-selected-packages
;;                (seq-uniq (append sanityinc/required-packages package-selected-packages))))))


;; 旧版 Emacs 自带的 GNU ELPA 签名密钥已过期：包列表验签失败会被丢弃，
;; 导致 GNU ELPA 上的包（diminish、corfu、vertico……）全都"找不到"。
;; 新机器上先关掉验签刷新一次、装上 gnu-elpa-keyring-update 拿到新密钥，再正常继续。
(unless (package-installed-p 'gnu-elpa-keyring-update)
  (let ((package-check-signature nil))
    (condition-case err
        (progn
          (unless (assq 'gnu-elpa-keyring-update package-archive-contents)
            (package-refresh-contents)
            (setq sanityinc/refreshed-during-startup t))
          (package-install 'gnu-elpa-keyring-update))
      (error (message "Couldn't install gnu-elpa-keyring-update: %S" err)))))


(defun sanityinc/maybe-widen-package-menu-columns ()
  "Widen some columns of the package menu table to avoid truncation."
  (when (boundp 'tabulated-list-format)
    (setq package-version-column-width 20)
    (let ((longest-archive-name (apply 'max (mapcar 'length (mapcar 'car package-archives)))))
      (setq package-archive-column-width longest-archive-name))))

(add-hook 'package-menu-mode-hook 'sanityinc/maybe-widen-package-menu-columns)


(provide 'init-elpa)
;;; init-elpa.el ends here
