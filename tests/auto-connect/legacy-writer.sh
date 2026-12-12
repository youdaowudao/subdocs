#!/bin/bash
# Historical input fixture. Execute the original 1.0.4 writer in an isolated
# home. Give only this child a local, synthetic model list and a CLI stub.
set -euo pipefail
umask 077
old="$1"
base="$2"
mkdir -p "$base/bin"
cat >"$base/bin/curl" <<'SH'
#!/bin/bash
set -e
while test "$#" -gt 1 && test "$1" != -o;do shift;done
test "$1" = -o
cat >/dev/null
printf '%s\n' '{"models":[{"name":"models/gemini-3.8-flash","supportedGenerationMethods":["generateContent"]},{"name":"models/gemini-4-carbon","supportedGenerationMethods":["generateContent"]}]}' > "$2"
printf '200'
SH
# The old installer starts App via nohup. Do not launch a real client while
# generating profile data.
printf '#!/bin/sh\nexit 0\n' > "$base/bin/nohup"
chmod 700 "$base/bin/curl" "$base/bin/nohup"
ln -s "$base/bin/nohup" "$base/bin/agy"
for style in bash zsh fish app;do
  target="$base/$style"
  action=cli
  login="$style"
  if [[ "$style" = app ]];then
    [[ "$(uname -s)" = Darwin ]] || continue
    action=connect;login=zsh
  fi
  mkdir -p "$target"
  HOME="$target" SHELL="/bin/$login" ZDOTDIR="$target" XDG_CONFIG_HOME="$target/.config" \
    PATH="$base/bin:/usr/bin:/bin" USEGOODAI_KEY="sk-synthetic-legacy-$style" \
    /bin/bash "$old" "$action" > /dev/null
done
