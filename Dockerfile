
# Base image
FROM ubuntu:22.04

# -------------------------------------------------------
# Set non-interactive mode
# -------------------------------------------------------
ENV DEBIAN_FRONTEND=noninteractive

# -------------------------------------------------------
# Install base dependencies
# -------------------------------------------------------
RUN apt-get update && apt-get install -y \
    curl \
    wget \
    unzip \
    jq \
    git \
    zip \
    libicu-dev \
    ca-certificates \
    openjdk-17-jdk \
    openjdk-21-jdk \
    && rm -rf /var/lib/apt/lists/*

# -------------------------------------------------------
# Create non-root user (UID/GID 65522)
# -------------------------------------------------------
RUN groupadd -g 65522 buildpiper \
    && useradd -m -u 65522 -g 65522 -s /bin/bash buildpiper

# -------------------------------------------------------
# Install Android SDK
# -------------------------------------------------------
ENV ANDROID_SDK_ROOT=/opt/android-sdk

RUN mkdir -p ${ANDROID_SDK_ROOT}/cmdline-tools \
    && cd ${ANDROID_SDK_ROOT}/cmdline-tools \
    && curl -sSL https://dl.google.com/android/repository/commandlinetools-linux-9477386_latest.zip \
       -o cmdline-tools.zip \
    && unzip -q cmdline-tools.zip \
    && rm cmdline-tools.zip \
    && mv cmdline-tools latest

# -------------------------------------------------------
# Update PATH
# -------------------------------------------------------
ENV PATH=${ANDROID_SDK_ROOT}/cmdline-tools/latest/bin:${ANDROID_SDK_ROOT}/platform-tools:${PATH}

# -------------------------------------------------------
# Accept Android licenses and install SDK packages
# -------------------------------------------------------
RUN yes | sdkmanager --licenses \
    && sdkmanager \
       "platform-tools" \
       "platforms;android-33" \
       "build-tools;33.0.2"

# -------------------------------------------------------
# Install multiple Gradle versions
# -------------------------------------------------------
ENV GRADLE_HOME_BASE=/opt/gradle

RUN mkdir -p ${GRADLE_HOME_BASE} \
    && cd /tmp \
    && curl -fSL --retry 3 https://services.gradle.org/distributions/gradle-8.4-bin.zip -o gradle-8.4-bin.zip \
    && curl -fSL --retry 3 https://services.gradle.org/distributions/gradle-8.9-bin.zip -o gradle-8.9-bin.zip \
    && curl -fSL --retry 3 https://services.gradle.org/distributions/gradle-9.4.1-bin.zip -o gradle-9.4.1-bin.zip \
    && echo "2ab2958f2a1e51120c326cad6f385153bb11ee93b3c216c5fccebfdfbb7ec6cb  gradle-9.4.1-bin.zip" | sha256sum -c - \
    && unzip -tq gradle-8.4-bin.zip \
    && unzip -tq gradle-8.9-bin.zip \
    && unzip -tq gradle-9.4.1-bin.zip \
    && unzip -q gradle-8.4-bin.zip -d ${GRADLE_HOME_BASE} \
    && unzip -q gradle-8.9-bin.zip -d ${GRADLE_HOME_BASE} \
    && unzip -q gradle-9.4.1-bin.zip -d ${GRADLE_HOME_BASE} \
    && rm -f gradle-*.zip

# -------------------------------------------------------
# Default Gradle & Java versions
# -------------------------------------------------------
ENV JAVA_VERSION=17 \
    GRADLE_VERSION=9.4

# -------------------------------------------------------
# Prepare BuildPiper directories
# -------------------------------------------------------
RUN mkdir -p \
    /opt/buildpiper/shell-functions \
    /opt/android-sdk \
    /opt/gradle \
    /workspace \
    /bp \
    /home/buildpiper \
    && chown -R buildpiper:buildpiper \
       /opt/buildpiper \
       /opt/android-sdk \
       /opt/gradle \
       /workspace \
       /bp \
       /home/buildpiper

# -------------------------------------------------------
# Copy BuildPiper shell functions
# -------------------------------------------------------
COPY BP-BASE-SHELL-STEPS /opt/buildpiper/shell-functions/

# -------------------------------------------------------
# Copy build script
# -------------------------------------------------------
COPY build.sh /home/buildpiper/build.sh

# -------------------------------------------------------
# Set permissions and ownership
# -------------------------------------------------------
RUN chmod +x /opt/buildpiper/shell-functions/* \
    /home/buildpiper/build.sh \
    && chown -R buildpiper:buildpiper \
       /opt/buildpiper \
       /workspace \
       /home/buildpiper

# -------------------------------------------------------
# Environment variables
# -------------------------------------------------------
ENV SLEEP_DURATION="5s" \
    ACTIVITY_SUB_TASK_CODE="" \
    INSTRUCTION="" \
    HOME=/home/buildpiper \
    JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
    ANDROID_USER_HOME=/home/buildpiper/.android \
    GRADLE_USER_HOME=/home/buildpiper/.gradle

# -------------------------------------------------------
# Switch to non-root user
# -------------------------------------------------------
USER buildpiper

WORKDIR /workspace

# -------------------------------------------------------
# Entrypoint
# -------------------------------------------------------
ENTRYPOINT ["bash", "/home/buildpiper/build.sh"]