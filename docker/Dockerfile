# The base image is built by:
# UFL-Autonomy-Park/zed_ros2_wrapper_jetson

# Default image value matches that of the `jetson_build_dockerfile_from_sdk_and_l4T_version.sh` script

ARG BASE_IMAGE=zed_ros2_l4t_36.3.0_sdk_5.0.0
FROM ${BASE_IMAGE}

ARG ROS_DISTRO=humble
ENV ROS_DISTRO=${ROS_DISTRO}
ENV GROUND_WS=/root/ground_ws
ENV EXPERIMENT_WS=/root/experiment_ws

SHELL ["/bin/bash", "-c"]

# Install platform-specific packages
RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    build-essential \
    cmake \
    libboost-all-dev \
    liblcm-dev \
    python3-pip \
    python3-vcstool \
    python3-colcon-common-extensions \
    ros-${ROS_DISTRO}-rosidl-default-generators \
    ros-${ROS_DISTRO}-microstrain-inertial-driver \
    ros-${ROS_DISTRO}-velodyne \
    ros-${ROS_DISTRO}-robot-localization \
    && rm -rf /var/lib/apt/lists/*

RUN python3 -m pip install --no-cache-dir --index-url https://pypi.org/simple nmea-parser==0.5.0

RUN mkdir -p ${GROUND_WS}
RUN mkdir -p ${EXPERIMENT_WS}
RUN mkdir -p /etc/ground

RUN mkdir -p /tmp/ground_ws/src
COPY config/ground.repos /etc/ground/ground.repos
# Temporary clone so rosdep can get dependencies from package.xml
# This workspace is deleted after the image is built
RUN vcs import /tmp/ground_ws/src < /etc/ground/ground.repos
    
# rosdep
RUN apt-get update && \
    source /opt/ros/${ROS_DISTRO}/setup.bash && \
    rosdep install \
        --from-paths /tmp/ground_ws/src \
        --ignore-src \
        --rosdistro ${ROS_DISTRO} \
        -r -y && \
    rm -rf /var/lib/apt/lists/* && \
    rm -rf /tmp/ground_ws

# iproute2 for the entrypoint's network wait
RUN apt-get update && \
    apt-get install -y --no-install-recommends iproute2 && \
    rm -rf /var/lib/apt/lists/*

COPY docker/ros_entrypoint.sh \
    /sbin/ground_ros_entrypoint.sh

RUN chmod 755 /sbin/ground_ros_entrypoint.sh

#Start of Kyle's code - trying to add clearpath packages into the docker container so that jetson and husky can communicate
#Code is from https://docs.clearpathrobotics.com/docs/ros2humble/ros/installation/offboard_pc
RUN wget https://packages.clearpathrobotics.com/public.key -O - | apt-key add -
RUN sh -c 'echo \
    "deb https://packages.clearpathrobotics.com/stable/ubuntu $(lsb_release -cs) main" > \
    /etc/apt/sources.list.d/clearpath-latest.list'

RUN wget \
    https://raw.githubusercontent.com/clearpathrobotics/public-rosdistro/master/rosdep/50-clearpath.list \
    -O /etc/ros/rosdep/sources.list.d/50-clearpath.list
RUN rosdep update

RUN apt-get update && \
    apt-get install -y ros-humble-clearpath-desktop

#Adding robot.yaml file to container so that jetson and husky have the same DDS configuration
RUN mkdir -p /root/clearpath/
COPY docker/robot.yaml /root/clearpath/robot.yaml       

#installing ros2run and other packages for next step
RUN apt-get update && apt-get install -y --no-install-recommends \
    ros-${ROS_DISTRO}-ros2cli-common-extensions \
    ros-${ROS_DISTRO}-ros2run \
    && rm -rf /var/lib/apt/lists/*

#Need super_client_configuration_file.xml to be in container for the next command to work. Docker cannot access base computer files when building
COPY docker/super_client_configuration_file.xml /root/clearpath/super_client_configuration_file.xml
#generating an identical setup.bash on the jetson like it is on the husky
RUN source /opt/ros/humble/setup.bash && \
    ros2 run clearpath_generator_common generate_bash -s /root/clearpath/

#sourcing the setup.bash file with every new terminal on the jetson
RUN echo "source ~/clearpath/setup.bash" >> /root/.bashrc

#End of Kyle's code

WORKDIR ${GROUND_WS}

ENTRYPOINT ["/sbin/ground_ros_entrypoint.sh"]
