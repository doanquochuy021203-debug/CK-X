#!/usr/bin/env bash
set -u
kc=/home/candidate/exam/7/anna.kubeconfig
[ -s "$kc" ] || exit 1
[ "$(kubectl config --kubeconfig "$kc" current-context 2>/dev/null)" = 'anna@cka-c1' ] || exit 1
view() { kubectl config --kubeconfig "$kc" view --raw --minify -o jsonpath="$1" 2>/dev/null; }
[ "$(view '{.clusters[0].cluster.server}')" = 'https://k8s-api-server:6443' ] || exit 1
# Credentials embedded in the file, not referenced by path.
[ -n "$(view '{.users[0].user.client-certificate-data}')" ] || exit 1
[ -n "$(view '{.users[0].user.client-key-data}')" ] || exit 1
# Real authentication with the file only (its current context): user anna, and listing pods in dev-team works.
who=$(timeout 20 kubectl --kubeconfig "$kc" --request-timeout=10s auth whoami -o jsonpath='{.status.userInfo.username}' 2>/dev/null) || exit 1
[ "$who" = anna ] || exit 1
timeout 20 kubectl --kubeconfig "$kc" --request-timeout=10s -n dev-team get pods >/dev/null 2>&1
