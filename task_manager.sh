#!/bin/bash

TASK_FILE="tasks.txt"
[ ! -f "$TASK_FILE" ] && touch "$TASK_FILE"

if [ -t 1 ]; then
    RED=$(tput setaf 1)
    GREEN=$(tput setaf 2)
    YELLOW=$(tput setaf 3)
    BLUE=$(tput setaf 4)
    RESET=$(tput sgr0)
else
    RED=""
    GREEN=""
    YELLOW=""
    BLUE=""
    RESET=""
fi


generate_id() {
    if [ ! -s "$TASK_FILE" ]; then
        echo 1
    else
        awk -F"|" 'END{print $1+1}' "$TASK_FILE"
    fi
}

validate_priority() {
    [[ "$1" == "high" || "$1" == "medium" || "$1" == "low" ]]
}

validate_status() {
    [[ "$1" == "pending" || "$1" == "in-progress" || "$1" == "done" ]]
}

validate_date() {
    [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    date -d "$1" "+%Y-%m-%d" >/dev/null 2>&1 || return 1
}

validate_id() {
    [[ "$1" =~ ^[0-9]+$ ]] && grep -q "^$1|" "$TASK_FILE"
}

ask_until_valid() {
    local prompt="$1"
    local func="$2"
    local value
    while true; do
        read -r -p "$prompt" value
        if $func "$value"; then
            printf "%s" "$value"
            return
        else
            echo "${RED}Invalid input${RESET}" >&2
        fi
    done
}

ask_menu_choice() {
    local max="$1"
    local value
    while true; do
        read -r -p "Choose: " value
        [[ "$value" =~ ^[0-9]+$ && "$value" -ge 1 && "$value" -le "$max" ]] && { echo "$value"; return; }
        echo "${RED}Invalid option${RESET}"
    done
}

add_task() {
    echo "${BLUE}--- Add Task ---${RESET}"
    while true; do
        read -r -p "Title: " title
        [[ -n "$title" && ! "$title" =~ \| ]] && break
        echo "${RED}Invalid input${RESET}"
    done
    priority=$(ask_until_valid "Priority (high/medium/low): " validate_priority)
    echo ""
    due=$(ask_until_valid "Due Date (YYYY-MM-DD): " validate_date)
    echo ""
    id=$(generate_id)
    printf "%s|%s|%s|%s|pending\n" "$id" "$title" "$priority" "$due" >> "$TASK_FILE"
    echo "${GREEN}Task Added${RESET}"
}

print_tasks() {
    printf "%-5s %-25s %-12s %-12s %-15s\n" "ID" "Title" "Priority" "Due Date" "Status"
    echo "--------------------------------------------------------------------------"
    awk -F"|" '{printf "%-5s %-25s %-12s %-12s %-15s\n",$1,$2,$3,$4,$5}'
}

list_tasks() {
    echo "1) All"
    echo "2) By Status"
    echo "3) By Priority"
    echo "4) Sort by Due Date"
    opt=$(ask_menu_choice 4)
    case $opt in
        1) print_tasks < "$TASK_FILE" ;;
        2)
            st=$(ask_until_valid "Status (pending/in-progress/done): " validate_status)
            echo ""
            print_tasks < <(awk -F"|" -v s="$st" '$5==s' "$TASK_FILE")
            ;;
        3)
            pr=$(ask_until_valid "Priority (high/medium/low): " validate_priority)
            echo ""
            print_tasks < <(awk -F"|" -v p="$pr" '$3==p' "$TASK_FILE")
            ;;
        4)
            print_tasks < <(sort -t"|" -k4 "$TASK_FILE")
            ;;
    esac
}

update_task() {
    id=$(ask_until_valid "Task ID: " validate_id)
    echo ""
    old=$(grep "^$id|" "$TASK_FILE")
    IFS="|" read -r _ title priority due status <<< "$old"
    echo "1) Title"
    echo "2) Priority"
    echo "3) Due Date"
    echo "4) Status"
    field=$(ask_menu_choice 4)
    case $field in
        1)
            while true; do
                read -r -p "New Title: " new
                [[ -n "$new" && ! "$new" =~ \| ]] && { title="$new"; break; }
                echo "${RED}Invalid input${RESET}"
            done
            ;;
        2)
            priority=$(ask_until_valid "New Priority: " validate_priority)
            echo ""
            ;;
        3)
            due=$(ask_until_valid "New Due Date: " validate_date)
            echo ""
            ;;
        4)
            status=$(ask_until_valid "New Status: " validate_status)
            echo ""
            ;;
    esac
    tmp=$(mktemp)
    awk -F"|" -v id="$id" -v t="$title" -v p="$priority" -v d="$due" -v s="$status" '
    BEGIN{OFS="|"}
    $1==id {$2=t;$3=p;$4=d;$5=s}
    {print}
    ' "$TASK_FILE" > "$tmp"
    mv "$tmp" "$TASK_FILE"
    echo "${GREEN}Updated${RESET}"
}

delete_task() {
    id=$(ask_until_valid "Task ID: " validate_id)
    echo ""
    while true; do
        read -r -p "Confirm (y/n): " c
        [[ "$c" == "y" ]] && break
        [[ "$c" == "n" ]] && return
        echo "${RED}Invalid input${RESET}"
    done
    tmp=$(mktemp)
    awk -F"|" -v id="$id" '$1!=id' "$TASK_FILE" > "$tmp"
    mv "$tmp" "$TASK_FILE"
    echo "${GREEN}Deleted${RESET}"
}

regex_search() {
    while true; do
        read -r -p "Regex Pattern: " pattern
        [[ -n "$pattern" ]] && break
        echo "${RED}Invalid input${RESET}"
    done
    echo ""
    grep -E "$pattern" "$TASK_FILE"
}

export_csv() {
    if [ ! -s "$TASK_FILE" ]; then
        echo "${YELLOW}No tasks to export${RESET}"
        return
    fi

    while true; do
        read -r -p "CSV File Name (.csv): " file
        [[ "$file" =~ ^[a-zA-Z0-9._-]+\.csv$ ]] && break
        echo "${RED}Invalid name${RESET}"
    done

    {
        echo "ID,Title,Priority,Due Date,Status"
        awk -F"|" '{printf "%s,%s,%s,%s,%s\n",$1,$2,$3,$4,$5}'
    } < "$TASK_FILE" > "$file"

    echo "${GREEN}Export completed successfully${RESET}"
}


reports() {
    echo "1) Summary"
    echo "2) Overdue"
    echo "3) Priority Report"
    r=$(ask_menu_choice 3)
    case $r in
        1)
            echo "Pending: $(grep -c "|pending" "$TASK_FILE")"
            echo "In-Progress: $(grep -c "|in-progress" "$TASK_FILE")"
            echo "Done: $(grep -c "|done" "$TASK_FILE")"
            ;;
        2)
            today=$(date +%Y-%m-%d)
            awk -F"|" -v t="$today" '$4<t && $5!="done"' "$TASK_FILE"
            ;;
        3)
            for p in high medium low; do
                echo "Priority: $p"
                awk -F"|" -v pr="$p" '$3==pr' "$TASK_FILE"
                echo ""
            done
            ;;
    esac
}

while true; do
    echo ""
    echo "${YELLOW}====== SUPER TASK MANAGER ======${RESET}"
    echo "1) Add"
    echo "2) List"
    echo "3) Update"
    echo "4) Delete"
    echo "5) Regex Search"
    echo "6) Reports"
    echo "7) Export CSV"
    echo "8) Exit"
    choice=$(ask_menu_choice 8)
    case $choice in
        1) add_task ;;
        2) list_tasks ;;
        3) update_task ;;
        4) delete_task ;;
        5) regex_search ;;
        6) reports ;;
        7) export_csv ;;
        8) echo "Goodbye"; exit ;;
    esac
done

