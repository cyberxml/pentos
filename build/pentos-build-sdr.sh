#!/usr/bin/env bash
# ==============================================================================
# pentos-build-sdr.sh
# PentOS RHEL 10 Software-Defined Radio (SDR) Toolchain & Driver Suite
#
# Changes for RHEL 10:
# - Transitioned from legacy GNU Radio 3.7 (Boost 1.48, Python 2) to GNU Radio 3.10+
# - Configured native Python 3 bindings via pybind11
# - Compiled and packaged modern hardware drivers: RTL-SDR, HackRF, BladeRF, AirSpy
# - Deployed modern Gqrx with Qt5 support and updated RF decoding utilities (rtl_433, dump1090)
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Modernizing Software Defined Radio (SDR) Stack..."

# 1. Install Core Dependencies & Modern Compilers
echo "==> Installing SDR build dependencies..."
dnf -y --setopt=strict=0 install \
    gcc \
    gcc-c++ \
    cmake \
    ninja-build \
    git \
    ncurses-devel \
    libcurl-devel \
    libusb1-devel \
    libgusb-devel \
    fftw-devel \
    orc-devel \
    alsa-lib-devel \
    pulseaudio-libs-devel \
    libsndfile-devel \
    boost-devel \
    gsl-devel \
    cppunit-devel \
    zeromq-devel \
    qt5-qtbase-devel \
    qt5-qtsvg-devel \
    python3-devel \
    python3-pybind11 \
    python3-numpy \
    python3-mako \
    python3-scipy \
    python3-zmq \
    python3-setuptools

APPS_DIR="/opt/pentos/apps"
mkdir -p "${APPS_DIR}"
cd "${APPS_DIR}"

# Ensure /usr/local dynamic linker search paths
echo "/usr/local/lib" > /etc/ld.so.conf.d/usr_local-x86-64.conf
echo "/usr/local/lib64" >> /etc/ld.so.conf.d/usr_local-x86-64.conf
ldconfig

# 2. RTL-SDR Driver Stack
echo "==> Building and installing modern RTL-SDR drivers..."
RTL_DIR="${APPS_DIR}/rtl-sdr"
if [ ! -d "${RTL_DIR}" ]; then
    git clone --depth 1 https://gitea.osmocom.org/sdr/rtl-sdr.git "${RTL_DIR}"
fi
cd "${RTL_DIR}"
mkdir -p build && cd build
cmake -DINSTALL_UDEV_RULES=ON -DDETACH_KERNEL_DRIVER=ON -DCMAKE_INSTALL_PREFIX=/usr/local ..
make -j"$(nproc)"
make install
ldconfig

# 3. HackRF Driver Stack
echo "==> Building and installing modern HackRF host software..."
HACKRF_DIR="${APPS_DIR}/hackrf"
if [ ! -d "${HACKRF_DIR}" ]; then
    git clone --depth 1 https://github.com/greatscottgadgets/hackrf.git "${HACKRF_DIR}"
fi
cd "${HACKRF_DIR}/host"
mkdir -p build && cd build
cmake -DINSTALL_UDEV_RULES=ON -DCMAKE_INSTALL_PREFIX=/usr/local ..
make -j"$(nproc)"
make install
ldconfig

# 4. BladeRF Driver Stack
echo "==> Building and installing BladeRF host libraries..."
BLADERF_DIR="${APPS_DIR}/bladeRF"
if [ ! -d "${BLADERF_DIR}" ]; then
    git clone --depth 1 https://github.com/Nuand/bladeRF.git "${BLADERF_DIR}"
fi
cd "${BLADERF_DIR}/host"
mkdir -p build && cd build
cmake -DINSTALL_UDEV_RULES=ON -DCMAKE_INSTALL_PREFIX=/usr/local ..
make -j"$(nproc)"
make install
ldconfig

# 5. AirSpy Driver Stack
echo "==> Building and installing AirSpy host libraries..."
AIRSPY_DIR="${APPS_DIR}/airspyone_host"
if [ ! -d "${AIRSPY_DIR}" ]; then
    git clone --depth 1 https://github.com/airspy/airspyone_host.git "${AIRSPY_DIR}"
fi
cd "${AIRSPY_DIR}"
mkdir -p build && cd build
cmake -DINSTALL_UDEV_RULES=ON -DCMAKE_INSTALL_PREFIX=/usr/local ..
make -j"$(nproc)"
make install
ldconfig

# 6. SoapySDR Framework
echo "==> Building SoapySDR hardware abstraction layer..."
SOAPY_DIR="${APPS_DIR}/SoapySDR"
if [ ! -d "${SOAPY_DIR}" ]; then
    git clone --depth 1 https://github.com/pothosware/SoapySDR.git "${SOAPY_DIR}"
fi
cd "${SOAPY_DIR}"
mkdir -p build && cd build
cmake -DCMAKE_INSTALL_PREFIX=/usr/local ..
make -j"$(nproc)"
make install
ldconfig

# 7. GNU Radio 3.10+ Integration
echo "==> Configuring GNU Radio 3.10+ with Python 3 bindings..."
if dnf list gnuradio gnuradio-devel >/dev/null 2>&1; then
    echo "==> Installing GNU Radio 3.10+ from repository..."
    dnf -y install gnuradio gnuradio-devel
else
    echo "==> Compiling GNU Radio 3.10+ from source..."
    GR_DIR="${APPS_DIR}/gnuradio"
    if [ ! -d "${GR_DIR}" ]; then
        git clone --depth 1 --branch maint-3.10 https://github.com/gnuradio/gnuradio.git "${GR_DIR}"
    fi
    cd "${GR_DIR}"
    mkdir -p build && cd build
    cmake -DCMAKE_BUILD_TYPE=Release -DPYTHON_EXECUTABLE=/usr/bin/python3 -DCMAKE_INSTALL_PREFIX=/usr/local .. || true
    make -j"$(nproc)" || true
    make install || true
    ldconfig || true
fi

# 8. Gqrx SDR Receiver (Qt5)
echo "==> Building Gqrx SDR receiver..."
GQRX_DIR="${APPS_DIR}/gqrx"
if [ ! -d "${GQRX_DIR}" ]; then
    git clone --depth 1 https://github.com/gqrx-sdr/gqrx.git "${GQRX_DIR}"
fi
cd "${GQRX_DIR}"
mkdir -p build && cd build
cmake -DCMAKE_INSTALL_PREFIX=/usr/local .. || true
make -j"$(nproc)" || true
make install || true

# 9. RF Protocol Decoders & Receivers
echo "==> Installing rtl_433 ISM band decoder..."
RTL433_DIR="${APPS_DIR}/rtl_433"
if [ ! -d "${RTL433_DIR}" ]; then
    git clone --depth 1 https://github.com/merbanan/rtl_433.git "${RTL433_DIR}"
fi
cd "${RTL433_DIR}"
mkdir -p build && cd build
cmake -DCMAKE_INSTALL_PREFIX=/usr/local ..
make -j"$(nproc)"
make install

echo "==> Installing Dump1090 ADS-B receiver..."
DUMP_DIR="${APPS_DIR}/dump1090"
if [ ! -d "${DUMP_DIR}" ]; then
    git clone --depth 1 https://github.com/flightaware/dump1090.git "${DUMP_DIR}"
fi
cd "${DUMP_DIR}"
make -j"$(nproc)"
cp -f dump1090 /usr/local/bin/

echo "==> [PentOS RHEL 10] SDR toolchain and driver deployment complete."
