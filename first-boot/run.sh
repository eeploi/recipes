# The release: eeploi-helper downloads it, checks its signature and every file against the signed
# manifest, and runs its steps, each with first-boot/start.sh in front of it. A step that fails
# reports itself; a refusal or a failed check, the user data reports. first-boot.conf goes either way.
# D-33: every check runs at the first boot.
STEP="Recipes $RECIPES_VERSION"
RECIPES_RC=0
/usr/local/sbin/eeploi-helper first-boot "$RECIPES_VERSION" "$PROVIDER" || RECIPES_RC=$?
rm -f "$FIRST_BOOT_CONF"
# A failed step or check: the first one's line, again, so it is the line reported, not the helper's
# result line.
[ "$RECIPES_RC" -eq 0 ] || { sleep 1; grep -m 1 -E '^(step|check) failed ' "$OUTPUT" >&2 || true; exit "$RECIPES_RC"; }
