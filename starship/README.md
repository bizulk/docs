# Reproduire la configuration Starship

Ce dossier reproduit la configuration Starship (prompt bash + statusline Claude Code) mise en
place sur la machine d'origine, en évitant les deux pièges déjà rencontrés : le paquet distro
`starship` et une Nerd Font installée mais jamais réellement activée dans le terminal (GNOME
Terminal et Yakuake, les deux terminaux utilisés sur les machines personnelles Ubuntu GNOME,
sont tous les deux pris en charge automatiquement par le script).

## Contenu

- `install.sh` — script idempotent qui fait tout le travail (voir en tête du fichier pour le
  détail de chaque étape).
- `starship.toml` — config Starship à déployer dans `~/.config/starship.toml` (icônes + profil
  `claude-code`).
- `statusline-last-skill.sh` — helper utilisé par la statusline Claude Code, déployé dans
  `~/.claude/statusline-last-skill.sh`.

## Pourquoi curl et pas le paquet de la distro

Le paquet `starship` fourni par la distribution avait posé problème par le passé. L'installation
officielle recommandée passe par le script curl :

```sh
curl -sS https://starship.rs/install.sh | sh
```

C'est ce que fait `install.sh` (il vérifie d'abord qu'aucun paquet distro `starship` n'est
installé en parallèle, ce qui créerait la même confusion qu'avant).

## Lancer le script

```sh
cd ~/Documents/starship-setup   # ou l'endroit où ce dossier a été copié
bash install.sh
```

Relançable sans risque : chaque étape vérifie l'état actuel avant d'agir. En particulier, les
étapes Yakuake/Konsole et Claude Code sont **sautées proprement si l'outil correspondant n'est
pas encore installé** sur la machine cible, et se complètent automatiquement si vous relancez le
script plus tard, une fois l'outil installé.

### Tester d'abord dans un environnement jetable

Pas besoin de VirtualBox — Docker et distrobox suffisent pour un test sans toucher au système :

```sh
# Option Docker (le plus rapide)
docker run -it --rm -v "$PWD":/setup debian:trixie bash -c \
  "apt update && apt install -y curl unzip fontconfig jq && cd /setup && bash install.sh"

# Option distrobox (persistant, pratique pour itérer)
distrobox create --name test-starship --image debian:trixie
distrobox enter test-starship
```

## Points à vérifier après l'installation

- `starship --version` doit pointer vers `/usr/local/bin/starship` (pas de paquet apt en
  parallèle — le script vous prévient sinon).
- La Nerd Font doit apparaître dans `fc-list | grep -i nerd`.
- **GNOME Terminal (le terminal par défaut sur Ubuntu GNOME)** : géré automatiquement via
  `gsettings` (police du profil par défaut mise à `FiraCode Nerd Font Mono`). Ce point **doit
  être lancé depuis une vraie session graphique** (pas un simple SSH sans bus dbus), sinon
  l'étape est sautée — relancer `install.sh` en local dans ce cas.
- **Konsole/Yakuake** : géré automatiquement aussi (profil dédié + `DefaultProfile`, sauf si un
  `DefaultProfile` personnalisé existait déjà — dans ce cas le script laisse un message au lieu
  d'écraser votre choix).
- **Pour tout autre terminal** (le script ne le gère pas) : il faut sélectionner la Nerd Font
  manuellement dans les préférences du terminal. **Avoir les fichiers de police installés ne
  suffit pas** — c'est précisément ce qui avait causé la confusion la première fois : la police
  était installée mais pas activée dans le profil du terminal.
- Si la police n'apparaît pas tout de suite dans la liste du terminal : fermer/rouvrir le
  terminal ; si ça persiste, se reconnecter à la session (redémarrage en dernier recours).
- Si Claude Code est installé sur la machine cible : ouvrir une nouvelle session et vérifier que
  la statusline personnalisée (modèle, dossier, branche git, coût, dernier skill utilisé)
  s'affiche.

## Références

- Guide officiel Starship : <https://starship.rs/guide/>
- Configuration Starship : <https://starship.rs/config/>
- Billet de blog (tmux/nvim/Starship) : <https://stfn.pl/blog/92-tmux-nvim-starship/>
