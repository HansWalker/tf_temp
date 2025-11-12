set -euo pipefail
# NEED TO SET THIS!
export CARLA_ROOT="/mnt/hdd/AutoDrive_Project/carla_0.9.15"


# Use current working directory as repo root
REPO_ROOT="$(pwd)"


# --- ROUTES / naming ---
export ROUTES="${REPO_ROOT}/Routes/longest6.xml"
export NAME="42routes"    # base name (becomes ${NAME}_${iter})
BASE_NAME="$NAME"

# --- iterations window (kept as in your template) ---
iterations=3
ITERATION_BEGIN=""      # empty => 0
ITERATION_END=""        # empty => iterations-1
MAX_ATTEMPTS=5
export SUBSET=True

# Optional per-iteration subset overrides (unchanged behavior)
subset_starts=()
subset_ends=()
subset_iters=()

# Resume control: pass --resume True only when set truthy
export RESUME=false

: "${PYTHONPATH:=}"


# --- point to the carla_garage copies of leaderboard and scenario_runner (use CWD) ---
export LEADERBOARD_ROOT="${REPO_ROOT}/leaderboard"
export SCENARIO_RUNNER_ROOT="${REPO_ROOT}/scenario_runner"

# --- PYTHONPATH (swap to carla_garage dirs) ---
export PYTHONPATH="$PYTHONPATH:${CARLA_ROOT}/PythonAPI"
export PYTHONPATH="$PYTHONPATH:${CARLA_ROOT}/PythonAPI/carla"
export PYTHONPATH="$PYTHONPATH:${CARLA_ROOT}/PythonAPI/carla/dist/carla-0.9.15-py3.7-linux-x86_64.egg"
export PYTHONPATH="$PYTHONPATH:${LEADERBOARD_ROOT}:${LEADERBOARD_ROOT}/team_code:${SCENARIO_RUNNER_ROOT}"

# --- TF++ agent + config inside carla_garage (use CWD) ---
export TEAM_AGENT="${REPO_ROOT}/team_code/sensor_agent.py"
export TEAM_CONFIG="${REPO_ROOT}/pretrained_models/all_towns"

# --- leaderboard args you added (paths kept local to carla_garage) ---
export REPETITIONS=1
export DEBUG_CHALLENGE=1
export CHALLENGE_TRACK_CODENAME="MAP"
export CHECKPOINT_ENDPOINT="${LEADERBOARD_ROOT}/results.json"
export DEBUG_CHECKPOINT_ENDPOINT="${LEADERBOARD_ROOT}/debug_results.json"

# -------- Ctrl-C handling ----------
cleanup() {
  kill -- -$$ 2>/dev/null || true
  exit 130
}
trap cleanup INT TERM

# -------- discover route id bounds from XML ----------
first_route_id=$(grep -oP '(?<=<route id=")\d+' "$ROUTES" | head -n 1)
last_route_id=$(grep -oP '(?<=<route id=")\d+' "$ROUTES" | tail -n 1)

# -------- iteration window resolution ----------
iter_begin="${ITERATION_BEGIN:-}"; [[ -z "$iter_begin" ]] && iter_begin=0
iter_end="${ITERATION_END:-}";     [[ -z "$iter_end"   ]] && iter_end=$((iterations - 1))
(( iter_begin < 0 )) && iter_begin=0
max_iter=$((iterations - 1)); (( iter_end > max_iter )) && iter_end=$max_iter

# -------- subset list length ----------
subset_len=${#subset_iters[@]}

# -------- optional --resume flag ----------
resume_flag=()
if [[ "$RESUME" == "True" || "$RESUME" == "true" || "$RESUME" == "1" ]]; then
  resume_flag=(--resume True)
fi

# -------- main loop ----------
for ((iter=iter_begin; iter<=iter_end; iter++)); do
  export NAME="${BASE_NAME}_${iter}"
  export SEED="${iter}"
  export RECORD_PATH=""   # leave empty unless you want frame recording

  # Default: run every route individually
  route_ids=()
  for (( r=first_route_id; r<=last_route_id; r++ )); do
    route_ids+=("$r")
  done

  # Optional per-iteration subset overrides
  if [[ "$SUBSET" == "True" && $subset_len -gt 0 ]]; then
    tmp_ids=()
    for (( i=0; i<subset_len; i++ )); do
      [[ "${subset_iters[$i]}" == "$iter" ]] || continue
      s="${subset_starts[$i]-}"; e="${subset_ends[$i]-}"
      [[ -z "$s" ]] && s="$first_route_id"
      [[ -z "$e" ]] && e="$last_route_id"
      [[ "$s" =~ ^[0-9]+$ && "$e" =~ ^[0-9]+$ ]] || continue
      (( s < first_route_id )) && s="$first_route_id"
      (( e > last_route_id )) && e="$last_route_id"
      (( s > e )) && continue
      for (( r=s; r<=e; r++ )); do tmp_ids+=("$r"); done
    done
    [[ ${#tmp_ids[@]} -gt 0 ]] && route_ids=("${tmp_ids[@]}")
  fi

  echo "[run] Iteration ${iter}/${iterations}: NAME=${NAME}, SEED=${SEED}, routes=${route_ids[*]}"

  # One call per route (with retries)
  for routes_subset in "${route_ids[@]}"; do
    attempts=0
    success=0
    while (( attempts < MAX_ATTEMPTS )); do
      set +e
      python3 "${LEADERBOARD_ROOT}/leaderboard/leaderboard_evaluator_local.py" \
        --routes="${ROUTES}" \
        --routes-subset="${routes_subset}" \
        --repetitions="${REPETITIONS}" \
        --track="${CHALLENGE_TRACK_CODENAME}" \
        --checkpoint="${CHECKPOINT_ENDPOINT}" \
        --debug-checkpoint="${DEBUG_CHECKPOINT_ENDPOINT}" \
        --agent="${TEAM_AGENT}" \
        --agent-config="${TEAM_CONFIG}" \
        --debug="${DEBUG_CHALLENGE}" \
        --record="${RECORD_PATH}" \
        "${resume_flag[@]}" \
        --name="${NAME}" \
        --seed="${SEED}"
      status=$?
      set -e

      if (( status == 0 )); then
        success=1
        echo "[✓] ${NAME} route='${routes_subset}'"
        break
      fi
      attempts=$((attempts + 1))
      echo "[x] Attempt ${attempts}/${MAX_ATTEMPTS} failed (iter ${iter}, route '${routes_subset}', exit ${status}). Retrying in 5s…"
      sleep 5
    done

    (( success == 0 )) && echo "[!] ${NAME} route='${routes_subset}' failed after ${attempts} attempts."
  done
done

trap - INT TERM
echo "[run] All iterations complete."