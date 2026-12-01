#!/usr/bin/env bash
# Terminal Music Player
# By Daniel Louis
# Created: 11/13/2026
# This Bash script will play an audio clip within the terminal with a visual progression bar 

config_file="$HOME/.music_player/.mus_pla_config"
play_lists="$HOME/.music_player/.play_list"
config_dir="$HOME/.music_player/"
dir="$HOME/Music"

play_song() {
    local song_path="$1"

    if [[ ! -f "$song_path" ]]; then
        echo "Error: Song file does not exist." >&2
        return 1
    fi

    echo "Now Playing: $(basename "$song_path")"

    mpv --no-video -- "$song_path"
}

list_songs_in_dir() {
    songs=()
    local song

    if [[ ! -d "$dir" ]]; then
        echo "Error: Music directory does not exist." >&2
        return 1
    fi

    while IFS= read -r -d '' song; do
        songs+=("$song")

    done < <(find "$dir" -type f \( \
        -iname "*.mp3" -o \
        -iname "*.flac" -o \
        -iname "*.wav" -o \
        -iname "*.ogg" \
    \) -print0 | sort -z)
}

list_songs(){
    list_songs_in_dir
    # Display available songs
        index=1

        for song in "${songs[@]}"; do
            echo "$index - $(basename "$song")"
            ((index+=1))
        done
}

create_playlist() {
    local playlist_name
    local song_input
    local selected_song
    local index
    local song
    local -a playlist=()
    local -a songs=()

    list_songs_in_dir || return 1

    if (( ${#songs[@]} == 0 )); then
        echo "No songs found in the music directory."
        echo "Unable to create a playlist."
        return 0
    fi

    echo "Enter a name for the playlist."
    read -r -p "Playlist Name: " playlist_name || return 1

    if [[ -z "$playlist_name" ]]; then
        echo "Error: Playlist name cannot be empty."
        return 1
    fi
    if grep -Fxq -- "[$playlist_name]" "$play_lists"; then
        echo "Error: Playlist '$playlist_name' already exists."
        return 1
    fi

    while true; do

        if (( ${#songs[@]} == 0 )); then
            echo "All available songs have been added."
            break
        fi

        echo
        echo "Select a number corresponding to the song to be added."
        echo "Select one number at a time."
        echo

        # Display available songs
        index=1

        for song in "${songs[@]}"; do
            echo "$index - $(basename "$song")"
            ((index+=1))
        done

        echo "0 - Finish and save playlist"

        read -r -p "Song Number: " song_input || return 1

        if [[ "$song_input" == "0" ]]; then
            break

        elif ! [[ "$song_input" =~ ^[1-9][0-9]*$ ]]; then
            echo "Please enter a valid number."

        elif (( song_input > ${#songs[@]} )); then
            echo "Please select a song from the list."

        else
            selected_song="${songs[song_input-1]}"

            # Add song to playlist
            playlist+=("$selected_song")

            # Remove song from available songs
            unset 'songs[song_input-1]'

            # Rebuild array indexes
            songs=("${songs[@]}")

            echo "Added: $(basename "$selected_song")"
            echo "Songs in playlist: ${#playlist[@]}"
        fi
    done

    if (( ${#playlist[@]} == 0 )); then
        echo "Playlist is empty. Nothing saved."
        return 0
    fi

    # Save playlist to file
    {
        printf '[%s]\n' "$playlist_name"
        printf '%s\n' "${playlist[@]}"
        printf '\n'
    } >> "$play_lists" || {
        echo "Error: Could not save playlist." >&2
        return 1
    }

    echo "Playlist '$playlist_name' successfully created."
}

display_songs() {
    local index=1
    local song

    for song in "$@"; do
        echo "$index - $(basename "$song")"
        ((index+=1))
    done
}

save_modified_playlist() {
    local target="$1"
    local playlist_name="$2"

    shift 2

    local -a updated_playlist=("$@")

    local temp_file
    local line
    local count=0
    local replacing=false

    temp_file=$(mktemp "${play_lists}.XXXXXX") || return 1

    if ! {
        while IFS= read -r line || [[ -n "$line" ]]; do

            # Identify playlist headers
            if [[ "$line" =~ ^\[.*\]$ ]]; then
                ((count+=1))

                if (( count == target )); then

                    # Write updated playlist
                    printf '[%s]\n' "$playlist_name"

                    if (( ${#updated_playlist[@]} > 0 )); then
                        printf '%s\n' "${updated_playlist[@]}"
                    fi

                    printf '\n'

                    replacing=true
                    continue

                else
                    replacing=false
                fi
            fi

            # Preserve other playlists
            if [[ "$replacing" == "false" ]]; then
                printf '%s\n' "$line"
            fi

        done < "$play_lists"
    } > "$temp_file"; then

        rm -f -- "$temp_file"
        echo "Error: Could not write playlist." >&2
        return 1
    fi

    # Verify selected playlist was encountered
    if (( count < target )); then
        rm -f -- "$temp_file"
        echo "Error: Playlist no longer exists." >&2
        return 1
    fi

    # Replace original file
    if ! mv -- "$temp_file" "$play_lists"; then
        rm -f -- "$temp_file"
        echo "Error: Could not update playlist file." >&2
        return 1
    fi
}

modify_playlist() {
    local -a playlists=()
    local -a playlist=()
    local -a songs=()
    local -a available_songs=()

    local playlist_input
    local selected_playlist
    local song_input
    local selected_song
    local existing_song
    local song
    local name
    local choice
    local duplicate
    local temp_file
    local index=1

    # Check if playlists exist
    if [[ ! -s "$play_lists" ]]; then
        echo "No playlists found."
        return 0
    fi

    # Retrieve playlist names
    mapfile -t playlists < <(
        sed -n 's/^\[\(.*\)\]$/\1/p' "$play_lists"
    )

    if (( ${#playlists[@]} == 0 )); then
        echo "No playlists found."
        return 0
    fi

    echo "Select a playlist to modify."
    echo

    # Display available playlists
    for name in "${playlists[@]}"; do
        echo "$index - $name"
        ((index+=1))
    done

    echo "0 - Cancel"

    echo -n "Playlist Number: "
    read -r playlist_input || return 1

    # Validate playlist selection
    if [[ "$playlist_input" == "0" ]]; then
        return 0

    elif ! [[ "$playlist_input" =~ ^[1-9][0-9]*$ ]]; then
        echo "Invalid selection."
        return 1

    elif (( playlist_input > ${#playlists[@]} )); then
        echo "Playlist does not exist."
        return 1
    fi

    selected_playlist="${playlists[playlist_input-1]}"

    # Load songs from selected playlist
    mapfile -t playlist < <(
        awk -v target="$playlist_input" '
            /^\[.*\]$/ {
                count++
                next
            }

            count == target && NF {
                print
            }
        ' "$play_lists"
    )

    # Modification menu
    while true; do
        echo
        echo "Modifying Playlist: $selected_playlist"
        echo "Songs in Playlist: ${#playlist[@]}"
        echo
        echo "1) View Songs"
        echo "2) Add Songs"
        echo "3) Remove Songs"
        echo "4) Save Changes and Return"
        echo "5) Cancel Changes"

        echo -n "Select an option: "
        read -r choice || return 1

        case "$choice" in

            1)
                # View current playlist
                if (( ${#playlist[@]} == 0 )); then
                    echo "Playlist is empty."
                else
                    display_songs "${playlist[@]}"
                fi
                ;;

            2)
                # Retrieve songs from music directory
                list_songs_in_dir || return 1

                available_songs=()

                # Exclude songs already in playlist
                for song in "${songs[@]}"; do
                    duplicate=false

                    for existing_song in "${playlist[@]}"; do
                        if [[ "$song" == "$existing_song" ]]; then
                            duplicate=true
                            break
                        fi
                    done

                    if [[ "$duplicate" == "false" ]]; then
                        available_songs+=("$song")
                    fi
                done

                # Add songs
                while true; do

                    if (( ${#available_songs[@]} == 0 )); then
                        echo "No additional songs available."
                        break
                    fi

                    echo
                    echo "Available Songs:"
                    display_songs "${available_songs[@]}"
                    echo "0 - Return"

                    echo -n "Song Number: "
                    read -r song_input || return 1

                    if [[ "$song_input" == "0" ]]; then
                        break

                    elif ! [[ "$song_input" =~ ^[1-9][0-9]*$ ]]; then
                        echo "Invalid selection."

                    elif (( song_input > ${#available_songs[@]} )); then
                        echo "Song does not exist."

                    else
                        selected_song="${available_songs[song_input-1]}"

                        playlist+=("$selected_song")

                        unset 'available_songs[song_input-1]'

                        available_songs=("${available_songs[@]}")

                        echo "Added: $(basename "$selected_song")"
                    fi
                done
                ;;

            3)
                # Remove songs
                while true; do

                    if (( ${#playlist[@]} == 0 )); then
                        echo "Playlist is empty."
                        break
                    fi

                    echo
                    echo "Select a song to remove:"
                    display_songs "${playlist[@]}"
                    echo "0 - Return"

                    echo -n "Song Number: "
                    read -r song_input || return 1

                    if [[ "$song_input" == "0" ]]; then
                        break

                    elif ! [[ "$song_input" =~ ^[1-9][0-9]*$ ]]; then
                        echo "Invalid selection."

                    elif (( song_input > ${#playlist[@]} )); then
                        echo "Song does not exist."

                    else
                        selected_song="${playlist[song_input-1]}"

                        unset 'playlist[song_input-1]'

                        playlist=("${playlist[@]}")

                        echo "Removed: $(basename "$selected_song")"
                    fi
                done
                ;;

            4)
                # Save changes
                save_modified_playlist \
                    "$playlist_input" \
                    "$selected_playlist" \
                    "${playlist[@]}" || return 1

                echo "Playlist '$selected_playlist' successfully updated."
                return 0
                ;;

            5)
                echo "Changes discarded."
                return 0
                ;;

            *)
                echo "Invalid option."
                ;;
        esac
    done
}

delete_playlist(){
    local -a playlists=()
    local playlist_input
    local selected_playlist
    local confirmation
    local temp_file
    local index=1
    local name

    # Check if playlists exist
    if [[ ! -s "$play_lists" ]]; then
        echo "No playlists found."
        return 0
    fi

    # Retrieve playlist names
    mapfile -t playlists < <(
        sed -n 's/^\[\(.*\)\]$/\1/p' "$play_lists"
    )

    if (( ${#playlists[@]} == 0 )); then
        echo "No playlists found."
        return 0
    fi

    echo "Select a playlist to delete."
    echo

    # Display playlists
    for name in "${playlists[@]}"; do
        echo "$index - $name"
        ((index+=1))
    done

    echo "0 - Cancel"

    echo -n "Playlist Number: "
    read -r playlist_input || return 1

    # Validate selection
    if [[ "$playlist_input" == "0" ]]; then
        echo "Deletion cancelled."
        return 0

    elif ! [[ "$playlist_input" =~ ^[1-9][0-9]*$ ]]; then
        echo "Invalid selection."
        return 1

    elif (( playlist_input > ${#playlists[@]} )); then
        echo "Playlist does not exist."
        return 1
    fi

    selected_playlist="${playlists[playlist_input-1]}"

    # Confirm deletion
    read -r -p "Delete '$selected_playlist'? (y/n): " confirmation

    if [[ "$confirmation" != "y" && "$confirmation" != "Y" ]]; then
        echo "Deletion cancelled."
        return 0
    fi

    # Create temporary file
    temp_file=$(mktemp "${play_lists}.XXXXXX") || return 1

    # Remove selected playlist and its songs
    if awk -v target="$playlist_input" '
        /^\[.*\]$/ {
            count++
            deleting = (count == target)
        }

        !deleting {
            print
        }
    ' "$play_lists" > "$temp_file"; then

        if mv -- "$temp_file" "$play_lists"; then
            echo "Playlist '$selected_playlist' successfully deleted."
        else
            rm -f -- "$temp_file"
            echo "Error: Could not update playlist file." >&2
            return 1
        fi

    else
        rm -f -- "$temp_file"
        echo "Error: Could not delete playlist." >&2
        return 1
    fi
}

manage_playlist(){
    while true; do
        echo "Select what to do:"
        echo "1) Create Playlist"
        echo "2) Delete Playlist"
        echo "3) Modify Playlist"
        echo "4) Return to Menu"
        echo -n "Select an option:"
        read input
        case "$input" in 
            1) 
                create_playlist
                ;;
            2)
                delete_playlist
                ;;
            3) 
                modify_playlist
                ;;
            4)
                return 0
                ;;
            *) 
                echo "Please select from the list."
                ;;
        esac    
    done
}

play_selected_song() {
    local -a songs=()
    local song_input
    local selected_song

    # Retrieve songs from music directory
    list_songs_in_dir || return 1

    # Check if songs exist
    if (( ${#songs[@]} == 0 )); then
        echo "No songs found in the music directory."
        return 1
    fi

    while true; do
        echo
        echo "Select a song to play:"
        display_songs "${songs[@]}"
        echo "0 - Return to Menu"

        echo -n "Song Number: "
        read -r song_input || return 1

        if [[ "$song_input" == "0" ]]; then
            return 0

        elif ! [[ "$song_input" =~ ^[1-9][0-9]*$ ]]; then
            echo "Please enter a valid number."

        elif (( song_input > ${#songs[@]} )); then
            echo "Please select a song from the list."

        else
            selected_song="${songs[song_input-1]}"

            play_song "$selected_song"
            return $?
        fi
    done
}

play_random_song() {
    local -a songs=()
    local random_index
    local selected_song

    # Retrieve songs from the music directory
    list_songs_in_dir || return 1

    # Check if songs exist
    if (( ${#songs[@]} == 0 )); then
        echo "No songs found in the music directory."
        return 1
    fi

    # Generate a random array index
    random_index=$(( RANDOM % ${#songs[@]} ))

    # Retrieve the selected song path
    selected_song="${songs[random_index]}"

    # Play the selected song
    play_song "$selected_song"
}

songs_found(){
    local song_count
    song_count=$(find "$dir" -type f \( \
    -iname "*.mp3" -o \
    -iname "*.flac" -o \
    -iname "*.wav" -o \
    -iname "*.ogg" \
\) | wc -l)

    echo "$song_count"
}

update_dir(){
        #Check and add config doc if it does not exist
    if [[ ! -f "$config_file" ]]; then
        touch "$config_file" || {
            echo "Error: Could not create $config_file" >&2
            return 1
        }
    fi

    echo "Current Music Directory: $dir"

    read -r -p "Enter new music directory: " input || return 1


    while true; do

         #check if the new directory is the old one 
        if [[ -z "$input" ]]; then
            echo "No changes made."
            return 0
        fi

        # Expand ~/Music if entered
        if [[ "$input" == "~/"* ]]; then
            input="$HOME/${input#\~/}"
        fi
        if [[ ! -d "$input" ]]; then
            echo -e "Directory Does not exist, please enter an existing directory or type \"Exit\""
            echo -n "Please Enter a new directory: "
            read input
        elif [[ "$input" == "Exit" || "$input" == "exit" ]]; then
            return 0
        else
            echo "Setting new directory"
            key="dir"
            new_dir=$(cd -- "$input" && pwd -P) || return 1
            sed -i "s|^${key}=.*|${key}=${new_dir}|" "$config_file"

            echo "Directory has been updated to $new_dir"
            return 0
        fi
    done
}

#Adds the config files 
add(){
    #Check and add config directory 
    if [[ ! -d "$config_dir" ]]; then
        mkdir -p "$config_dir" || {
            echo "Error: Could not create $dir" >&2
            return 1
        }
    fi
    #Check and add config doc if it does not exist
    if [[ ! -f "$config_file" ]]; then
        touch "$config_file" || {
            echo "Error: Could not create $config_file" >&2
            return 1
        }
       echo "dir=$dir" > "$config_file" || {
            echo "Error: Could not write to $config_file" >&2
            return 1
        }
    fi
    #Check and add the Play List file that will save playlists 
    if [[ ! -f "$play_lists" ]]; then
        touch "$play_lists" || {
            echo "Error: Could not create $play_lists" >&2
            return 1
        }
    fi
}

shuffle_playlists() {
    local -a playlist=()
    local line
    local temp_file
    local playlist_count=0

    if [[ ! -s "$play_lists" ]]; then
        echo "No playlists found."
        return 0
    fi

    temp_file=$(mktemp "${play_lists}.XXXXXX") || return 1

    while IFS= read -r line || [[ -n "$line" ]]; do

        if [[ "$line" =~ ^\[.*\]$ ]]; then

            # Shuffle songs from the previous playlist
            if (( ${#playlist[@]} > 0 )); then
                printf '%s\n' "${playlist[@]}" | shuf
            fi

            if (( playlist_count > 0 )); then
                printf '\n'
            fi

            # Write the next playlist name
            printf '%s\n' "$line"

            # Reset the array
            playlist=()

            ((playlist_count+=1))

        elif [[ -n "$line" ]]; then

            # Add song to the current playlist array
            playlist+=("$line")

        fi

    done < "$play_lists" > "$temp_file"

    # Shuffle the final playlist
    if (( ${#playlist[@]} > 0 )); then
        printf '%s\n' "${playlist[@]}" | shuf >> "$temp_file"
    fi

    printf '\n' >> "$temp_file"

    # Replace the original playlist file
    if ! mv -- "$temp_file" "$play_lists"; then
        rm -f -- "$temp_file"
        echo "Error: Could not save shuffled playlists."
        return 1
    fi

    echo "All playlists successfully shuffled."
    echo "Playlists shuffled: $playlist_count"
}

view_playlists() {
    local line

    if [[ ! -s "$play_lists" ]]; then
        echo "No playlists found."
        return 0
    fi

    echo "Saved Playlists:"
    echo "========================================"

    while IFS= read -r line || [[ -n "$line" ]]; do

        if [[ "$line" =~ ^\[.*\]$ ]]; then
            echo
            echo "Playlist: ${line:1:-1}"
            echo "----------------------------------------"

        elif [[ -n "$line" ]]; then
            echo "  - $(basename "$line")"
        fi

    done < "$play_lists"

    echo
}

play_playlist() {
    local -a playlists=()
    local -a playlist=()
    local playlist_input
    local selected_playlist
    local song
    local name
    local index=1

    # Check if playlists exist
    if [[ ! -s "$play_lists" ]]; then
        echo "No playlists found."
        return 0
    fi

    # Retrieve playlist names
    mapfile -t playlists < <(
        sed -n 's/^\[\(.*\)\]$/\1/p' "$play_lists"
    )

    if (( ${#playlists[@]} == 0 )); then
        echo "No playlists found."
        return 0
    fi

    echo "Select a playlist to play."
    echo

    # Display available playlists
    for name in "${playlists[@]}"; do
        echo "$index - $name"
        ((index+=1))
    done

    echo "0 - Return to Menu"

    echo -n "Playlist Number: "
    read -r playlist_input || return 1

    # Validate selection
    if [[ "$playlist_input" == "0" ]]; then
        return 0

    elif ! [[ "$playlist_input" =~ ^[1-9][0-9]*$ ]]; then
        echo "Invalid selection."
        return 1

    elif (( playlist_input > ${#playlists[@]} )); then
        echo "Playlist does not exist."
        return 1
    fi

    selected_playlist="${playlists[playlist_input-1]}"

    # Retrieve songs from selected playlist
    mapfile -t playlist < <(
        awk -v target="$playlist_input" '
            /^\[.*\]$/ {
                count++
                next
            }

            count == target && NF {
                print
            }
        ' "$play_lists"
    )

    # Check if playlist contains songs
    if (( ${#playlist[@]} == 0 )); then
        echo "Playlist is empty."
        return 0
    fi

    echo
    echo "Playing Playlist: $selected_playlist"
    echo "Songs in Playlist: ${#playlist[@]}"
    echo "========================================"

    # Play each song in saved order
    index=1

    for song in "${playlist[@]}"; do
        echo
        echo "Song $index of ${#playlist[@]}"

        if ! play_song "$song"; then
            echo "Unable to play song. Skipping."
        fi

        ((index+=1))
    done

    echo
    echo "Playlist '$selected_playlist' finished."
}

help() {
    cat <<EOF
============================================================
                    BASH MUSIC PLAYER
                         HELP MENU
============================================================

DESCRIPTION:
    A terminal-based music player for Linux that allows users
    to play local music files, create and manage playlists,
    and customize their music directory.

USAGE:
    ./music_player.sh
    ./music_player.sh --help

REQUIREMENTS:
    - Bash
    - MPV Media Player

    To install MPV on Ubuntu:
        sudo apt install mpv

SUPPORTED AUDIO FORMATS:
    - MP3 (.mp3)
    - FLAC (.flac)
    - WAV (.wav)
    - OGG (.ogg)

MAIN MENU:

    1) List Songs
       Displays all supported audio files found within the
       configured music directory and its subdirectories.

    2) Play Song
       Allows the user to select and play an individual song.

    3) Play Random Song
       Randomly selects and plays a song from the music
       directory.

    4) Manage Playlist
       Opens the playlist management menu.

        1) Create Playlist
           Create a uniquely named playlist by selecting
           songs from the music directory.

        2) Delete Playlist
           Permanently removes a saved playlist and its
           associated song references.

        3) Modify Playlist
           Add or remove songs from an existing playlist.
           Changes must be saved before returning.

        4) Return to Menu
           Returns to the main menu.

    5) View Playlists
       Displays all saved playlists and their associated songs.

    6) Shuffle Playlist
       Randomizes the song order within all saved playlists.
       The new order is saved and used for future playback
       until the playlists are shuffled again.

    7) Play Playlist
       Allows the user to select and play a saved playlist.
       Songs are played sequentially in their saved order.

    8) Change Music Directory
       Changes the directory used to locate music files.

    9) Help
        Opens this help message

    10) Exit
       Closes the music player.

PLAYBACK CONTROLS:

    Space           Pause or resume playback
    Left Arrow      Rewind
    Right Arrow     Fast-forward
    9               Decrease volume
    0               Increase volume
    m               Mute or unmute
    q               Exit current song

    During playlist playback, pressing q skips the current
    song and advances to the next song.

FILE LOCATIONS:

    Music Directory:
        $dir

    Configuration Directory:
        $config_dir

    Configuration File:
        $config_file

    Saved Playlists:
        $play_lists

IMPORTANT NOTES:

    - Deleting playlists does not delete actual music files.
    - Removing songs from playlists does not delete music files.
    - Duplicate songs cannot be added to the same playlist.
    - Playlists remain saved after closing the program.
    - Moving or renaming music files may invalidate saved paths.
    - Run the program in an interactive terminal for full
      functionality.

============================================================
EOF
    echo "Press any key to return"
    read input 
    return 0
}

play(){
    width=${width:-60}
    divider=$(printf '%*s\n' "$width" '' | tr ' ' '=')
    echo "$divider"
	echo "       Bash Music Player       "
	echo "$divider"

    add

    while true; do

        ####
        #Print what the Music Directory is: ~/Music by default 
        if [[ ! -f "$config_file" ]]; then
            echo "Music Directory: $HOME/Music"
        else 
            key="dir"
            dir=$(awk -F= -v key="$key" '$1 == key {print substr($0, index($0, "=") + 1); exit}' "$config_file")
            echo "Music Directory: $dir"
        fi
        #Songs Found: 24
        number=$(songs_found)
        echo "Songs Found: $number"
        ####

        echo "1) List Songs"
        echo "2) Play Song"
        echo "3) Play Random Song"
        echo "4) Manage Playlist"
        echo "5) View Playlists"
        echo "6) Shuffle Playlist"
        echo "7) Play Playlist"
        echo "8) Change Music Directory"
        echo "9) Help"
        echo "10) Exit"

        echo -n "Select an option:"
        read input
        case "$input" in 
            1)
                echo "Listing Songs"
                list_songs
                ;;
            2)
                echo "Play Song"
                play_selected_song
                ;;
            3) 
                echo "Play Random Song"
                play_random_song
                ;;
            4)
                echo "Manage Playlists"
                manage_playlist 
                ;;
            5)
                echo "View Playlists"
                view_playlists
                ;;
            6) 
                echo "Shuffle Playlist"
                shuffle_playlists
                ;;
            7) 
                echo "Play Playlist"
                play_playlist
                ;;
            8) 
                echo "Change Music Directory"
                update_dir "$@"
                ;;
            9)
                help
                ;;
            10)
                exit 0
                ;;
            *) 
                echo "Please select from the list."
                ;;
        esac
    done
}

play "$@"
