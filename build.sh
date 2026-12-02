#!/bin/bash

source /opt/buildpiper/shell-functions/functions.sh
source /opt/buildpiper/shell-functions/log-functions.sh

CODEBASE_LOCATION="${WORKSPACE}/${CODEBASE_DIR}"

logInfoMessage "📁 Build the code available at [$WORKSPACE] and mounted at [$CODEBASE_DIR]"
sleep "$SLEEP_DURATION"

cd "${CODEBASE_LOCATION}" || {
    logErrorMessage "❌ Failed to navigate to $CODEBASE_LOCATION. Directory does not exist."
    exit 1
}

# ===============================
# Set Java version dynamically
# ===============================

case "$JAVA_VERSION" in
  17)
    JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
    ;;
  21)
    JAVA_HOME="/usr/lib/jvm/java-21-openjdk-amd64"
    ;;
  *)
    logErrorMessage "Unsupported JAVA_VERSION: $JAVA_VERSION. Defaulting to Java 17"
    JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
    ;;
esac

export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"

logInfoMessage "Using Java: $(java -version 2>&1 | head -n 1)"
logInfoMessage "Java path: $(command -v java)"


# ===============================
# Configure Corporate Proxy CA
# ===============================

PROXY_CA_CERT="${PROXY_CA_CERT:-/src/trendmicro-root.crt}"

JAVA_TRUSTSTORE="$JAVA_HOME/lib/security/cacerts"
TRUSTSTORE_PASSWORD="changeit"

# Create custom truststore in writable workspace
CUSTOM_TRUSTSTORE="${WORKSPACE}/custom-cacerts"

if [[ ! -r "$JAVA_TRUSTSTORE" ]]; then
    logErrorMessage "❌ Java truststore is not readable: $JAVA_TRUSTSTORE"
    exit 1
fi

if [[ ! -w "$WORKSPACE" ]]; then
    logErrorMessage "❌ Workspace is not writable: $WORKSPACE"
    exit 1
fi

logInfoMessage "Corporate CA certificates: $PROXY_CA_CERT"

logInfoMessage "Creating custom Java truststore"

if ! cp "$JAVA_TRUSTSTORE" "$CUSTOM_TRUSTSTORE"; then
    logErrorMessage "❌ Failed to copy Java truststore"
    exit 1
fi

# Split comma-separated certificate paths
IFS=',' read -ra CERT_FILES <<< "$PROXY_CA_CERT"

# Import and verify each certificate
for CERT_FILE in "${CERT_FILES[@]}"; do

    # Remove leading/trailing whitespace
    CERT_FILE="$(echo "$CERT_FILE" | xargs)"

    [[ -z "$CERT_FILE" ]] && continue

    CERT_ALIAS="$(basename "$CERT_FILE")"
    CERT_ALIAS="${CERT_ALIAS%.*}"

    logInfoMessage "Processing corporate CA: $CERT_FILE"
    logInfoMessage "Certificate alias: $CERT_ALIAS"

    if [[ ! -f "$CERT_FILE" ]]; then
        logErrorMessage "❌ Certificate not found: $CERT_FILE"
        exit 1
    fi

    if ! keytool -importcert \
        -trustcacerts \
        -noprompt \
        -alias "$CERT_ALIAS" \
        -file "$CERT_FILE" \
        -keystore "$CUSTOM_TRUSTSTORE" \
        -storepass "$TRUSTSTORE_PASSWORD"; then

        logErrorMessage "❌ Failed to import certificate: $CERT_FILE"
        exit 1
    fi

    logInfoMessage "✅ Certificate imported: $CERT_ALIAS"

    # Verify imported certificate
    if keytool -list \
        -keystore "$CUSTOM_TRUSTSTORE" \
        -storepass "$TRUSTSTORE_PASSWORD" \
        -alias "$CERT_ALIAS" >/dev/null 2>&1; then

        logInfoMessage "✅ Certificate verification successful: $CERT_ALIAS"

    else
        logErrorMessage "❌ Certificate verification failed: $CERT_ALIAS"
        exit 1
    fi

done

logInfoMessage "✅ All corporate CA certificates imported and verified successfully"

# ===============================
# Configure Java to use custom truststore
# ===============================

export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Djavax.net.ssl.trustStore=${CUSTOM_TRUSTSTORE} -Djavax.net.ssl.trustStorePassword=${TRUSTSTORE_PASSWORD}"

logInfoMessage "Custom Java truststore configured: $CUSTOM_TRUSTSTORE"

logInfoMessage "JAVA_TOOL_OPTIONS: $JAVA_TOOL_OPTIONS"

# ===============================
# Set Gradle version dynamically
# ===============================

case "$GRADLE_VERSION" in
  8.4)
    GRADLE_PATH="/opt/gradle/gradle-8.4"
    ;;
  8.9)
    GRADLE_PATH="/opt/gradle/gradle-8.9"
    ;;
  9.4.1)
    GRADLE_PATH="/opt/gradle/gradle-9.4.1"
    ;;
  *)
    logErrorMessage "Unsupported GRADLE_VERSION: $GRADLE_VERSION. Defaulting to 9.4.1"
    GRADLE_PATH="/opt/gradle/gradle-9.4.1"
    ;;
esac

export GRADLE_HOME="$GRADLE_PATH"
export PATH="$GRADLE_HOME/bin:$PATH"

if [[ -d "$GRADLE_PATH" ]]; then

    GRADLE_VERSION_OUTPUT=$(gradle --version 2>/dev/null | grep Gradle | head -n 1)

    logInfoMessage "✅ Using Gradle: ${GRADLE_VERSION_OUTPUT:-Unknown or Not Found}"
    logInfoMessage "👉 Gradle path: $(command -v gradle)"

else
    logErrorMessage "❌ Gradle directory not found at $GRADLE_PATH"
    exit 1
fi

# ===============================
# Configure HTTP/HTTPS Proxy
# ===============================

if [[ -z "$PROXY_URL" ]]; then
    logErrorMessage "❌ PROXY_URL is not configured"
    exit 1
fi

# Extract proxy host and port
PROXY_HOST="${PROXY_URL#*://}"
PROXY_HOST="${PROXY_HOST%%:*}"

PROXY_PORT="${PROXY_URL##*:}"

if [[ -z "$PROXY_HOST" || -z "$PROXY_PORT" ]]; then
    logErrorMessage "❌ Invalid PROXY_URL: $PROXY_URL"
    exit 1
fi

export HTTP_PROXY="$PROXY_URL"
export HTTPS_PROXY="$PROXY_URL"
export http_proxy="$PROXY_URL"
export https_proxy="$PROXY_URL"

# Configure proxy for Gradle JVM
export GRADLE_OPTS="${GRADLE_OPTS:-} \
-Dhttp.proxyHost=$PROXY_HOST \
-Dhttp.proxyPort=$PROXY_PORT \
-Dhttps.proxyHost=$PROXY_HOST \
-Dhttps.proxyPort=$PROXY_PORT"

logInfoMessage "HTTP Proxy: $HTTP_PROXY"
logInfoMessage "HTTPS Proxy: $HTTPS_PROXY"
logInfoMessage "Proxy Host: $PROXY_HOST"
logInfoMessage "Proxy Port: $PROXY_PORT"
logInfoMessage "Gradle JVM proxy configured"

# ===============================
# Run Gradle Build
# ===============================

logInfoMessage "🚀 Starting processing at [$CODEBASE_LOCATION]"
logInfoMessage "🔧 Executing: gradle $INSTRUCTION"

gradle $INSTRUCTION
TASK_STATUS=$?
logInfoMessage "🧹 Removing Gradle project cache"

if [[ -d "${CODEBASE_LOCATION}/.gradle" ]]; then
    rm -rf "${CODEBASE_LOCATION}/.gradle"

    if [[ $? -eq 0 ]]; then
        logInfoMessage "✅ Gradle project cache removed"
    else
        logErrorMessage "⚠️ Failed to remove Gradle project cache"
    fi
fi
saveTaskStatus "${TASK_STATUS}" "${ACTIVITY_SUB_TASK_CODE}"
