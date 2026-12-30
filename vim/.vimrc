" Vims Standardeinstellungen behalten (eine eigene vimrc schaltet defaults.vim sonst ab)
unlet! skip_defaults_vim
source $VIMRUNTIME/defaults.vim

" Sway/Wayland: Vim nutzt nur das X11-Clipboard von Xwayland, das Sway nicht
" an Wayland-Programme weitergibt. Deshalb das +-Register über wl-clipboard spiegeln.
if !empty($WAYLAND_DISPLAY) && executable('wl-copy')
  augroup wayland_clipboard
    autocmd!
    autocmd TextYankPost * if v:event.regname ==# '+' | call system('wl-copy', getreg('+')) | endif
  augroup END
  nnoremap <silent> "+p :let @+ = system('wl-paste -n')<CR>"+p
  nnoremap <silent> "+P :let @+ = system('wl-paste -n')<CR>"+P
endif
