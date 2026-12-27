#!/usr/bin/env bash
# Single-PR pruning. All snapshot fields belong to base_gh_prune_selected.
# Read GitHub before local state so slow pagination never separates local
# preflight from a destructive operation.

base_gh_scope_origin() {
    local url push mappings overrides rc=0
    repository="$(base_gh_pr_target_repo)" || return 1
    url="$(git remote get-url --all origin)" || return 1
    [[ "${GH_REPO:-}" != */*/* || "$GH_REPO" == github.com/* ]] || return 1
    [[ "${GH_HOST:-github.com}" == github.com &&
       "$url" =~ ^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)([a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)$ ]] || return 1
    local name="${BASH_REMATCH[2]%.git}"
    [[ "${name,,}" == "${repository,,}" ]] || return 1
    destination="$url"
    ((with_remote)) || return 0
    push="$(git remote get-url --push --all origin)" || return 1
    mappings="$(git config --get-all remote.origin.fetch)" || return 1
    [[ "$push" == "$url" && "$mappings" == '+refs/heads/*:refs/remotes/origin/*' ]] || return 1
    # A URL push must not turn into a named remote, a rewrite, or a mirror.
    overrides="$(git config --get-regexp '^(url\..*\.(insteadof|pushinsteadof)|remote\.origin\.(pushurl|push|mirror|receivepack|uploadpack)|remote\..*github\.com.*\..*)$')" || rc=$?
    [[ "$rc" == 1 && -z "$overrides" ]]
}

base_gh_scope_pull() {
    local pages row info
    info="$(base_cli_gh_run api "repos/$repository" --jq '[.full_name,.default_branch] | @tsv')" || return 1
    local canonical="${info%$'\t'*}"
    [[ "$info" == *$'\t'* && "${canonical,,}" == "${repository,,}" ]] || return 1
    primary="${info#*$'\t'}"
    git check-ref-format "refs/heads/$primary" || return 1
    # Keep only evidence fields across pages. A failed last page invalidates
    # even a unique positive match on the first page.
    pages="$(base_cli_gh_run api "repos/$repository/pulls" --method GET --paginate \
        --raw-field state=all --raw-field per_page=100 --jq '
        map({number,state,merged_at,merge_commit_sha,branch:.head.ref,head:.head.sha,
             source:.head.repo.full_name,target:.base.repo.full_name,base:.base.ref})')" || return 1
    row="$(jq -ers --arg id "$number" --arg repo "${repository,,}" '
        def name: type=="string" and length>0 and (test("[[:cntrl:]]")|not);
        def oid: name and test("^([a-f0-9]{40}|[a-f0-9]{64})$");
        add | select(all(.[]; (.branch|name) and (.number|type=="number")))
        | . as $all | map(select((.number|tostring)==$id)) | select(length==1) | .[0] as $p
        | $all | map(select(.branch==$p.branch))
        | select(all(.[]; (.source|name and test("^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$")) and (.target|ascii_downcase)==$repo))
        | map(select((.source|ascii_downcase)==$repo)) as $owners
        | $p | select((.base|name) and (.head|oid) and
            ((.state=="open" and .merged_at==null) or
             (.state=="closed" and (.merged_at==null or
              ((.merged_at|fromdateiso8601)>0 and (.merge_commit_sha|oid))))))
        | [.branch,.head,.base,(if (.source|ascii_downcase)!=$repo then "fork"
            elif ($owners|length)!=1 then "shared"
            elif .merged_at!=null then "merged" else .state end),
            (.merge_commit_sha // "-")] | @tsv' <<< "$pages")" || return 1
    IFS=$'\t' read -r source_branch recorded base_ref disposition result_oid <<< "$row"
    git check-ref-format "refs/heads/$source_branch" && git check-ref-format "refs/heads/$base_ref"
}

base_gh_scope_refs() {
    local refs ref oid alias upstream live
    tracking_ref="refs/remotes/origin/$source_branch"
    local_tip='' tracking_tip='' upstream_ref='' remote_tip='' primary_tip=''
    refs="$(git for-each-ref --format='%(refname) %(objectname) %(symref)%09%(upstream)' \
        "$local_ref" "$tracking_ref" "refs/heads/$primary")" || return 1
    while IFS=$'\t' read -r ref upstream; do
        [[ -n "$ref" ]] || continue
        read -r ref oid alias <<< "$ref"
        case "$ref" in
            "$local_ref")
                local_tip="$oid" upstream_ref="$upstream"
                [[ -z "$alias" ]] || hold='symbolic local ref' ;;
            "$tracking_ref")
                if ((with_remote)); then
                    tracking_tip="$oid"
                    [[ -z "$alias" ]] || hold='symbolic tracking ref'
                fi ;;
            "refs/heads/$primary") primary_tip="$oid" ;;
        esac
    done <<< "$refs"
    if ((with_remote)); then
        live="$(git ls-remote --heads "$destination" "$local_ref")" || return 1
        if [[ -n "$live" ]]; then
            remote_tip="${live%%$'\t'*}"
            [[ "$live" == "$remote_tip"$'\t'"$local_ref" ]] || return 1
        fi
    fi
    return 0
}

base_gh_scope_checkout() {
    local path="$1" admin link metadata dirty top record at='' count=0 rc=1
    top="$(git rev-parse --show-toplevel)" || return 1
    if [[ "$path" == "$top" || "$path" == "$main_path" ]]; then
        hold='current or primary checkout'
        return 0
    fi
    [[ -f "$path/.git" && ! -L "$path/.git" && "$(cd "$path" && pwd -P)" == "$path" ]] || return 1
    admin="$(git -C "$path" rev-parse --absolute-git-dir)" || return 1
    [[ "${admin%/*}" == "$prune_common_dir/worktrees" &&
       "$(cd "$admin" && pwd -P)" == "$admin" &&
       "$(git -C "$path" rev-parse --path-format=absolute --git-common-dir)" == "$prune_common_dir" &&
       "$(git -C "$path" rev-parse --show-toplevel)" == "$path" &&
       ! -L "$admin/gitdir" && -f "$admin/gitdir" ]] || return 1
    base_gh_prune_attachment_file "$admin/gitdir" link || return 1
    link="${link%$'\n'}"
    [[ "$link" != *$'\n'* ]] || return 1
    [[ "$link" == /* ]] || link="$admin/$link"
    [[ "${link##*/}" == .git && "$(cd "${link%/*}" && pwd -P)" == "$path" ]] || return 1
    registration="$admin"
    for metadata in "$prune_common_dir"/base-review/worktrees/*.json; do
        [[ -e "$metadata" ]] || continue
        link="$(jq -er '.worktree_path | strings' "$metadata")" || return 1
        [[ "$link" != "$path" && ! "$link" -ef "$path" ]] || hold='review checkout'
    done
    while IFS= read -r -d '' record; do
        case "$record" in
            'worktree '*) at="${record#worktree }" ;;
            "branch $local_ref") [[ "$at" == "$path" ]] || return 1; ((++count)) ;;
            locked|'locked '*) [[ "$at" != "$path" ]] || hold='locked worktree' ;;
            'scope-status '*) rc="${record#scope-status }" ;;
        esac
    done < <(git worktree list --porcelain -z; printf '\0scope-status %s\0' "$?")
    ((rc == 0 && count == 1)) || return 1
    dirty="$(git -C "$path" status --porcelain=v1 --untracked-files=all --ignore-submodules=none)" || return 1
    [[ -z "$dirty" ]] || hold='dirty worktree'
    [[ -n "$hold" ]] || base_gh_worktree_prune_preflight "$path" "$source_branch" "$local_tip" "$primary" failure
}

base_gh_scope_snapshot() {
    local rc=0 tip reservation
    hold='' registration='' attached=''
    failure='cannot verify repository or origin mappings'
    base_gh_scope_origin || return 1
    failure='missing or inconsistent GitHub evidence'
    base_gh_scope_pull || return 1
    local_ref="refs/heads/$source_branch"
    case "$disposition" in
        fork|shared|open) hold="$disposition PR source" ;;
        closed) ((discard)) || hold='closed without --closed-unmerged' ;;
        merged) ((discard == 0)) || hold='selected PR is merged' ;;
    esac
    if [[ "$source_branch" == "$primary" || "$source_branch" == "$(base_gh_default_branch)" ]]; then
        hold='default branch'
    fi
    # No candidates exist for an excluded PR. Do not inspect a checkout
    # that may belong to another PR or present unread refs as absent.
    [[ -z "$hold" ]] || return 0
    failure='incomplete ref or origin inventory'
    base_gh_scope_refs || return 1
    failure='worktree inventory failed'
    prune_common_dir="$(git rev-parse --path-format=absolute --git-common-dir)" || return 1
    base_gh_list_worktree_branches >/dev/null || return 1
    attached="$(base_gh_prune_attached_worktree "$source_branch")" || return 1
    if [[ "$domain" == branch && -n "$attached" ]]; then hold="attached at $attached"; fi
    if [[ "$domain" == worktree && -n "$attached" ]]; then
        reservation="$(base_gh_prune_attached_worktree "$source_branch" reservations)" || return 1
        if [[ -n "$reservation" ]]; then
            hold="reserved by an in-progress operation at $reservation"
            return 0
        fi
        main_path="$(git worktree list --porcelain)" || return 1
        main_path="${main_path%%$'\n'*}" main_path="${main_path#worktree }"
        failure="invalid checkout or registration at $attached"
        base_gh_scope_checkout "$attached" || return 1
    fi
    [[ -z "$hold" ]] || return 0
    failure='cannot verify selected head'
    if [[ "$disposition" == merged ]]; then
        base_gh_branch_merged_head_covered "$recorded" "$result_oid" "$primary_tip" failure || rc=$?
        if ((rc == 1)); then hold="$failure"; return 0; fi
        ((rc == 0)) || return 1
    else
        base_gh_branch_commit_available "$recorded" failure || return 1
    fi
    for tip in "$local_tip" "$remote_tip" "$tracking_tip"; do
        [[ -n "$tip" ]] || continue
        base_gh_branch_tip_ancestor "$tip" "$recorded" failure || rc=$?
        if ((rc == 1)); then hold="tip $tip outside selected head"; rc=0; fi
        ((rc == 0)) || return 1
    done
    if [[ -n "$upstream_ref" ]]; then
        base_gh_prune_upstream_covered "$source_branch" "$local_tip" "$upstream_ref" failure || rc=$?
        if ((rc == 1)); then hold="uncovered or gone upstream $upstream_ref"; return 0; fi
        ((rc == 0)) || return 1
    fi
    return 0
}

base_gh_scope_signature() {
    printf '%q ' "$repository" "$destination" "$primary" "$primary_tip" "$base_ref" "$source_branch" \
        "$recorded" "$result_oid" "$disposition" "$prune_common_dir" "$attached" "$registration" \
        "$local_tip" "$upstream_ref" "$remote_tip" "$tracking_tip" "$hold"
}

base_gh_scope_apply() {
    local action artifact expected
    local -a actions=()
    base_gh_scope_snapshot || return 1
    printf 'PR #%s %s (%s), head %s\n' "$number" "$local_ref" "$disposition" "$recorded"
    if [[ -n "$hold" ]]; then
        printf 'Retained %s%s — %s\n' "$local_ref" "${attached:+ at $attached}" "$hold"
        return 0
    fi
    printf 'Mode %s, default %s, checkout %s, local %s\n' \
        "$([[ "$preview" == 1 ]] && printf PREVIEW || printf APPLY)" "$primary" "${attached:-none}" "${local_tip:-absent}"
    if ((with_remote)); then
        printf 'Origin %s, %s %s\n' "${remote_tip:-absent}" "$tracking_ref" "${tracking_tip:-absent}"
    fi
    if [[ "$domain" == worktree ]]; then
        [[ -z "$attached" ]] || actions+=(checkout local)
    else
        [[ -z "$local_tip" ]] || actions+=(local)
        [[ -z "$remote_tip" ]] || actions+=(remote)
        [[ -z "$tracking_tip" ]] || actions+=(tracking)
    fi
    if ((${#actions[@]} == 0)); then printf 'No matching artifacts remain.\n'; return 0; fi
    for action in "${actions[@]}"; do
        case "$action" in
            checkout) artifact="$attached" ;;
            local) artifact="$local_ref $local_tip" ;;
            remote) artifact="origin $local_ref $remote_tip" ;;
            tracking) artifact="$tracking_ref $tracking_tip" ;;
        esac
        if ((preview)); then printf 'Would remove %s\n' "$artifact"; continue; fi
        expected="$(base_gh_scope_signature)"
        base_gh_scope_snapshot || return 1
        failure="evidence changed before removing $artifact ${hold}"
        [[ "$(base_gh_scope_signature)" == "$expected" ]] || return 1
        failure="could not remove $artifact"
        case "$action" in
            checkout)
                base_gh_scope_checkout "$attached" || return 1
                [[ -z "$hold" && "$(base_gh_scope_signature)" == "$expected" ]] || return 1
                git worktree remove -- "$attached" || return 1
                attached='' registration='' ;;
            local)
                base_gh_branch_delete "$source_branch" "$local_tip" "$primary" failure direct || return 1
                local_tip='' upstream_ref='' ;;
            remote)
                # Use the verified URL to avoid Git's implicit tracking updates.
                git push --no-follow-tags --recurse-submodules=no "--force-with-lease=$local_ref:$remote_tip" \
                    "$destination" ":$local_ref" || return 1
                remote_tip='' ;;
            tracking)
                if [[ -n "$remote_tip" ]]; then
                    failure="origin still advertises $local_ref at $remote_tip, retaining $tracking_ref"
                    return 1
                fi
                git update-ref --no-deref -d "$tracking_ref" "$tracking_tip" || return 1
                tracking_tip='' ;;
        esac
        printf 'Removed %s\n' "$artifact"
        changed=1
    done
}

base_gh_prune_selected() {
    local domain="$1" number="$2" with_remote="$3" discard="$4" preview="$5"
    local repository destination primary primary_tip source_branch recorded disposition result_oid base_ref
    local local_ref local_tip tracking_ref tracking_tip remote_tip upstream_ref attached registration main_path
    local prune_common_dir hold failure started changed=0 status=0
    local -x GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1 GIT_OPTIONAL_LOCKS=0
    printf -v started '%(%s)T' -1
    printf 'PR #%s — %s prune\n' "$number" "$domain"
    if ! base_gh_scope_apply; then
        ((changed == 0)) || base_gh_error 'Partial cleanup. Earlier removals succeeded.'
        base_gh_error "PR #$number — $failure"
        status=1
    fi
    base_gh_prune_result "$preview" "$status" "$started"
    return "$status"
}
