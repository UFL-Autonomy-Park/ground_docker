# ground_docker
Docker stack for UF Autonomy Park ground robots to be used on Jetson AGX Orin with CUDA 12.2

## Build ZED base image
Clone our fork of the ZED ROS 2 wrapper
```bash
git clone https://github.com/UFL-Autonomy-Park/zed_ros2_wrapper_jetson.git
cd zed_ros2_wrapper_jetson
git switch autonomypark/humble-v5.0.0
```

Build the ROS 2 Humble, ZED SDK v5.0.0, L4T r36.3.0 base image
```bash
sudo ./docker/jetson_build_dockerfile_from_sdk_and_l4T_version.sh \
	l4t-r36.3.0 \
	zedsdk-5.0.0
```
## Pull Repo
Let `${ROBOT_TYPE}` denote your platform. Valid options are `b1,go1,husky,jackal`
```bash
git clone --recurse-submodules https://github.com/UFL-Autonomy-Park/ground_docker.git && cd ground_docker
cp ".env.${ROBOT_TYPE}" .env
```

> [!IMPORTANT]
> Edit `.env` with your settings now.

> [!WARNING]
> **Check the discovery server IP** in `config/fastdds/super_client_config.xml` (and `docker/robot.yaml` / `docker/super_client_configuration_file.xml` on Clearpath robots) against the IP reservations at https://autonomypark.org/software/ip-reservations/. As of writing, the discovery server is:
>
> | Site | Discovery server IP |
> | --- | --- |
> | Autonomy Park | `192.168.1.201` |
> | Indoor Lab | `192.168.1.203` |
>
> This README and the repo defaults use the Autonomy Park server (`192.168.1.201`), which is also the chrony time server (`TIME_SERVER` in `.env`).

## Hardware
> [!IMPORTANT]
> **Not done yet:** every USB device the stack uses should be mapped to a dedicated name with a udev rule, and the launch and `.env` should refer only to that name. Kernel names such as `/dev/ttyACM0` depend on plug-in and enumeration order, so two serial devices can swap names after a reboot. homebrew_docker does this for its quadcopter's flight controller (`/dev/ttyFC`, `scripts/setup-udev-fc.sh`). Here, the Microstrain (`/dev/microstrain_main`) and the Go1's Emlid (`/dev/emlid`) already get names, but no one has checked every device on every robot.

### Sensors: Zed
Set up your Zed camera with a factory calibration file before launching. Get your serial number by plugging in the Zed to the Jetson and running
```bash
lsusb -v 2>/dev/null | grep -A20 -i stereolabs
```

Use the 8-digit number and run
```bash
mkdir -p config/zed
ZED_SERIAL=${YOUR_ZED_SERIAL_NUMBER}
curl -fL \
  "https://calib.stereolabs.com/?SN=${ZED_SERIAL}" \
  -o "config/zed/SN${ZED_SERIAL}.conf"
```

> [!TIP]
> If you are the first person setting up the Zed, print the serial number using the label maker and attach it to the Zed so the next person does not have to do this.

### Sensors: Microstrain
Microstrain udev

### Sensors: LiDAR
LiDAR nmcli

### Sensors: GPS
Emlid udev, make sure plugged into USB to Ethernet adapter

`scripts/setup-udev-emlid.sh` installs `scripts/udev/98-emlid.rules`, which maps the Emlid Reach M+ (USB ID `3032:0012`) or Reach RS+ (`3032:0010`) to `/dev/emlid`. Run it once when setting up the Jetson. The rule stays installed across reboots, so it does not need running again.
```bash
sudo ./scripts/setup-udev-emlid.sh
ls -l /dev/emlid
```

> [!IMPORTANT]
> After swapping the receiver (e.g. M+ for RS+), or pulling a change to the rule, run the script again yourself. Nothing reruns it automatically. If `/dev/emlid` is missing, `lsusb | grep 3032` shows the receiver's ID; one not listed above needs adding to the rule. The receiver must output NMEA over Serial, USB-to-PC (ReachView, Position output).

### Base: Unitree
Unitree nmcli, make sure plugged into main Ethernet port

> [!IMPORTANT]
> **Go1 power-up order.** The pack that powers the Jetson, Emlid and MicroStrain draws too much at boot for the Go1 to start properly. Power on the Go1, wait until it stands, then plug in the Jetson and its accessories. If the Emlid loses power or is replugged while the stack runs, `emlid_interface` restarts by itself (every 2 s until `/dev/emlid` is back). If the MicroStrain is replugged, restart the stack (`sudo docker compose restart`). Check that `/<namespace>/sensors/gps/fix` is publishing before trusting `autonomy_park/pose`: without GNSS the EKF keeps publishing on the IMU and leg odometry alone and drifts.

## Time sync with chrony
> [!CAUTION]
> **The Indoor Lab does not run a chrony time server yet.** The startup gate refuses to start ROS until the clock agrees with `TIME_SERVER`, so a robot pointed at the Indoor Lab (`TIME_SERVER=192.168.1.203`, chrony `server 192.168.1.203`) will publish **no topics at all** until chrony is set up on the Indoor Lab discovery server. Everything below assumes the Autonomy Park (`192.168.1.201`).

Every computer that runs ROS 2 nodes uses chrony, synced to the lab time server on the discovery server (`192.168.1.201`). Message ages are computed across machines, so their clocks must agree, and chrony only steps the clock in its first few updates after boot; afterwards it slews it gradually instead of jumping it. The full guide, including the server and how to undo everything, is at https://autonomypark.org/networking/chrony-time-sync/.

> [!IMPORTANT]
> **No time server, no ROS.** The container will not start ROS until the clock agrees with `192.168.1.201` (see [Startup gate](#startup-gate-network-and-clock)). Do this section before building, since the `docker compose run` commands below go through the same gate.

On the Jetson, install chrony and point it at the lab time server. Installing chrony removes `systemd-timesyncd` (the two packages conflict; this won't be required once the lab goes to Ubuntu 26.04):
```bash
sudo apt-get install -y chrony
printf 'server 192.168.1.201 iburst prefer\n' | sudo tee /etc/chrony/conf.d/lab-time-server.conf
sudo systemctl restart chrony
sleep 30
chronyc sources
```

The `192.168.1.201` line should start with `^*` (selected source). After a reboot, check again with
```bash
chronyc tracking | grep -E "Reference ID|Stratum|System time"
```
and expect a `Reference ID` of `C0A801C9 (192.168.1.201)`.

### Clearpath robots (Husky, Jackal)
> [!IMPORTANT]
> The Clearpath robot's own computer also runs ROS 2 nodes, so it needs the same setup. SSH in to the robot computer (e.g. the Husky at `192.168.1.63`, see `docker/robot.yaml`) and run the same commands as above. If chrony is already installed there, `apt-get` does nothing and the `lab-time-server.conf` line, marked `prefer`, makes the lab server the selected source.

## Build and Run
Build the image
```bash
sudo docker compose build
```

Build `ground_ws` ([ground_common](https://github.com/UFL-Autonomy-Park/ground_common), the `ground_ws/src/ground_common` submodule)
```bash
sudo docker compose run --rm ground_bringup bash -lc '
    cd /root/ground_ws &&
    colcon build \
        --merge-install \
        --symlink-install \
        --cmake-args \
            -DCMAKE_BUILD_TYPE=Release
'
```

```bash
sudo chown -R "$USER:$USER" ground_ws/build ground_ws/install ground_ws/log
```

Run the container
```bash
sudo docker compose up -d
```

The robot moves only while the lab PC runs the dead man's switch
(ground_common's README):
```bash
ros2 run ground_sign_of_life sign_of_life
```

## Auto-start on boot
Starts the stack at boot and stops it cleanly at shutdown. The first script removes any previous auto-start, so this is safe to run again.
```bash
cd ~/ground_docker
sudo bash scripts/remove-autostart.sh
sudo bash scripts/setup-autostart.sh
sudo systemctl start ground-docker.service
systemctl is-enabled ground-docker.service
```

The last command should print `enabled`.

## After setup: changing `ground_ws`
After a `git pull` of this repository, or to use the newest ground_common:
```bash
cd ~/ground_docker
git pull
git submodule update --init
```
```bash
sudo docker compose run --rm --no-deps ground_bringup bash -lc '
    cd /root/ground_ws &&
    colcon build \
        --merge-install \
        --symlink-install \
        --cmake-args \
            -DCMAKE_BUILD_TYPE=Release
'
```
```bash
sudo chown -R "$USER:$USER" ground_ws/build ground_ws/install ground_ws/log
sudo docker compose up -d --force-recreate
```

To move to ground_common's newest commit on `main`, run
`git submodule update --init --remote` instead and commit the new submodule
commit. A change to a `package.xml`'s dependencies needs
`sudo docker compose build` first.

## Optional: Add your own package
First, ensure that your package does not require additional dependencies to build. Then, clone your repo and build it
```bash
mkdir -p experiment_ws/src
git clone \
	https://github.com/<owner>/<experiment_repo>.git \
	experiment_ws/src/<experiment-repo>
```
```bash
sudo docker compose \
    -f docker-compose.yml \
    -f sample.experiment.yml \
    run --rm --no-deps your_experiment bash -lc '
        cd /root/experiment_ws &&
        colcon build \
            --merge-install \
            --symlink-install \
            --cmake-args \
                -DCMAKE_BUILD_TYPE=Release
    '
```

Lastly, start both containers
```bash
sudo docker compose \
    -f docker-compose.yml \
    -f sample.experiment.yml \
    up -d
```

## Notes
> [!IMPORTANT]
> When running this image for the first time, the Zed AI models will need to download. Ensure the Jetson is connected to the internet. After the models are successfully downloaded, you can run the container on LAN only.

> [!WARNING]
> Always double check the discovery server IP in `config/fastdds/super_client_config.xml` (see [Pull Repo](#pull-repo)).

### Startup gate: network and clock
Fast DDS chooses which network addresses to advertise when a node starts and never re-scans. If ROS starts before the lab network connects, the robot's nodes run but are invisible to everything else. Before starting ROS (or any `docker compose run` command), the entrypoint waits for two things:

1. **Network:** the Jetson has a route to `TIME_SERVER` (the discovery server, `192.168.1.201` by default) with a source address, i.e. it is on the lab network.
2. **Clock:** the clock agrees with `TIME_SERVER` within 20 ms (`CLOCK_MAX_OFFSET_MS`) on 3 checks in a row.

> [!IMPORTANT]
> If either wait times out (`NETWORK_WAIT_TIMEOUT`, default 120 s; `CLOCK_WAIT_TIMEOUT`, default 60 s; all in `.env`, as is `TIME_SERVER`), the container exits without starting ROS and Docker restarts it, which repeats until both pass. A robot that cannot reach the discovery server therefore publishes **no topics at all**. This is on purpose: topics stamped by a wrong clock look like a working robot.

Check with
```bash
sudo docker compose logs ground_bringup | grep -E "Network up|No route|Clock"
```

Expect a `Network up` line and a `Clock in sync with 192.168.1.201` line. Repeated `Clock not yet in sync` lines ending in `ROS is not started` mean the robot cannot get time from the discovery server. On the Jetson, run `chronyc sources`: the `192.168.1.201` line must start with `^*`. If it does not, check that the discovery server is on and reachable (`ping -c 3 192.168.1.201`) and that chrony runs there (`chronyc tracking` on the server; https://autonomypark.org/networking/chrony-time-sync/).

> [!NOTE]
> The entrypoint is mounted from the repo (`docker/ros_entrypoint.sh`), so changes to it apply on the next `sudo docker compose up -d` without rebuilding the image.

> [!TIP]
> If the Jetson's IP address changes while the container is running, restart the container.

> [!NOTE]
> `docker ps` showing a container "Up 56 years" means it started before the clock was set (epoch 0) and is harmless on its own.

## TO-DO:
