#!/usr/bin/env bash

save_credentials() {
    local username password encoded
    IFS= read -r -p 'SBU Username: ' username || return 1
    IFS= read -rs -p 'Password: ' password || return 1
    printf '\n' >&2
    [[ -n $username && -n $password ]] || die 'Username and password must not be empty.'
    encoded=$(printf '%s\n%s' "$username" "$password" | base64 | tr -d '\n') || return 1
    printf 'add-generic-password -U -s %s -a portal -w %s\n' "$keychain_service" "$encoded" |
        security -i >/dev/null 2>&1 || return 1
    [[ $(security find-generic-password -s "$keychain_service" -a portal -w 2>/dev/null) == "$encoded" ]]
}

load_credentials() {
    local encoded credentials
    encoded=$(security find-generic-password -s "$keychain_service" -a portal -w 2>/dev/null) &&
        credentials=$(printf '%s' "$encoded" | base64 -D 2>/dev/null) || return 1
    [[ $credentials == *$'\n'* ]] || return 1
    username=${credentials%%$'\n'*}
    password=${credentials#*$'\n'}
    [[ -n $username && -n $password ]]
}
