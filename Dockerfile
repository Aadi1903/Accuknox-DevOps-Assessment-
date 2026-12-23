# Use a lightweight Debian base image compatible with netcat-openbsd (-N flag)
FROM debian:bookworm-slim

# Metadata
LABEL maintainer="Accuknox DevOps Trainee"
LABEL description="Wisecow HTTP web server serving fortune quotes with cowsay"

# Prevent interactive prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# fortune and cowsay are installed in /usr/games on Debian/Ubuntu
ENV PATH="/usr/games:${PATH}"

# Install runtime dependencies required by wisecow.sh:
# - fortune-mod: provides the 'fortune' command
# - cowsay: provides the 'cowsay' command
# - netcat-openbsd: provides 'nc' with support for the -lN flags used in wisecow.sh
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        fortune-mod \
        cowsay \
        netcat-openbsd \
        ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Create a dedicated non-root user and group for security
RUN groupadd -r wisecow && useradd -r -g wisecow -d /app -s /sbin/nologin wisecow

# Set working directory
WORKDIR /app

# Copy application source code and ensure ownership & execute permissions
# Note: wisecow.sh creates a FIFO file named 'response' in its working directory,
# so /app must be owned by the non-root user.
COPY --chown=wisecow:wisecow wisecow.sh /app/wisecow.sh
RUN chmod +x /app/wisecow.sh

# Switch to non-root user
USER wisecow

# Expose the port configured by SRVPORT in wisecow.sh
EXPOSE 4499

# Start the Wisecow server
CMD ["./wisecow.sh"]
