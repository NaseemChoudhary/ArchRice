#!/bin/bash
# Pass through directly when called with explicit CLI flags (e.g. fastfetch --version)
if [ "$#" -gt 0 ]; then
    exec fastfetch "$@"
fi

# Fixed logo box in terminal cells. Preserves aspect ratio so taller/wider
# transparent PNGs never stretch.
LOGO_WIDTH=30
LOGO_HEIGHT=18
CACHE_DIR="$HOME/.config/fastfetch/cache"

# Percentage chance (0-100) to pick a GIF when both PNGs and GIFs exist.
# 0 = PNGs only, 15-20 = rare GIFs, 100 = always pick a GIF if present.
GIF_CHANCE=20

# Draw the next item from a shuffle-bag queue (random without replacement).
# Reshuffles once when files are added/removed or the queue is missing/empty.
pick_from_bag() {
    local queue_file="$1"
    local list="$2"
    local picked tmp_file

    if [ ! -f "$queue_file" ] || [ ! -s "$queue_file" ] || [ "$(sort "$queue_file" 2>/dev/null)" != "$list" ]; then
        printf '%s\n' "$list" | shuf > "$queue_file"
    fi

    picked=$(head -n 1 "$queue_file")

    # Rotate head to tail so each image shows once per cycle (atomic replace)
    tmp_file=$(mktemp)
    if tail -n +2 "$queue_file" > "$tmp_file" 2>/dev/null; then
        printf '%s\n' "$picked" >> "$tmp_file"
        mv -f "$tmp_file" "$queue_file"
    else
        rm -f "$tmp_file"
    fi

    printf '%s\n' "$picked"
}

PNG_LIST=$(find "$CACHE_DIR" -maxdepth 1 -type f ! -name ".*" -iname "*.png" 2>/dev/null | sort)
GIF_LIST=$(find "$CACHE_DIR" -maxdepth 1 -type f ! -name ".*" -iname "*.gif" 2>/dev/null | sort)

if [ -z "$PNG_LIST" ] && [ -z "$GIF_LIST" ]; then
    exec fastfetch
fi

# Decide whether to pick a PNG or (rarely) a GIF
if [ -n "$PNG_LIST" ] && [ -n "$GIF_LIST" ]; then
    ROLL=$((RANDOM % 100))
    if [ "$ROLL" -lt "$GIF_CHANCE" ]; then
        IMAGE_PATH=$(pick_from_bag "$CACHE_DIR/.queue-gif" "$GIF_LIST")
    else
        IMAGE_PATH=$(pick_from_bag "$CACHE_DIR/.queue-png" "$PNG_LIST")
    fi
elif [ -n "$PNG_LIST" ]; then
    IMAGE_PATH=$(pick_from_bag "$CACHE_DIR/.queue-png" "$PNG_LIST")
else
    IMAGE_PATH=$(pick_from_bag "$CACHE_DIR/.queue-gif" "$GIF_LIST")
fi

# Detect Kitty graphics support (falls back to sixel for terminals like foot)
IS_KITTY=0
if [ -n "${KITTY_WINDOW_ID:-}" ] || [ "${TERM:-}" = "xterm-kitty" ]; then
    IS_KITTY=1
fi

EXT="${IMAGE_PATH##*.}"
EXT_LOWER="${EXT,,}"

if [ "$IS_KITTY" -eq 1 ]; then
    if [ "$EXT_LOWER" = "gif" ]; then
        # Decode/resize via ImageMagick + cache on disk to keep RAM low
        exec fastfetch \
            --logo-type kitty \
            --logo-animation-frame 0 \
            --logo-width "$LOGO_WIDTH" \
            --logo-height "$LOGO_HEIGHT" \
            --logo-preserve-aspect-ratio true \
            --logo "$IMAGE_PATH"
    else
        # Static PNG: native kitty-direct (instant, zero ImageMagick, minimal RAM)
        exec fastfetch \
            --logo-type kitty-direct \
            --logo-width "$LOGO_WIDTH" \
            --logo-height "$LOGO_HEIGHT" \
            --logo-preserve-aspect-ratio true \
            --logo "$IMAGE_PATH"
    fi
else
    exec fastfetch \
        --logo-type sixel \
        --logo-height "$LOGO_HEIGHT" \
        --logo-preserve-aspect-ratio true \
        --logo "$IMAGE_PATH"
fi
