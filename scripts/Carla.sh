declare -i TRIES=20

if [ $1 -eq 1 ]; then
    export version="0.9.11"
elif [ $1 -eq 2 ]; then
    export version="0.9.15"
else
    echo "Invalid Carla version"
    exit 1
fi

for ((i=1; i<=$TRIES; i++)); do
    bash /mnt/hdd/AutoDrive_Project/carla_${version}/CarlaUE4.sh -port=2000 -RenderOffScreen -carla-server
    sleep 5
done