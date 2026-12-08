# ArcShell packaging — builds nothing (there's no C++ yet), just installs the
# org.arcos.shell Plasma/Shell KPackage via ECM's plasma_install_package() macro.
#
# STATUS: written against the documented shape of KF6Package/ECM's Plasma packaging
# macros and the pattern plasma-workspace itself uses for org.kde.plasma.desktop's own
# CMakeLists.txt. Not run through cmake anywhere — this container has no Qt6/KF6
# development packages or network access to fetch them. Run `cmake -S packaging -B build`
# on the actual build machine (or inside build.sh's CI container) to validate it.
cmake_minimum_required(VERSION 3.16)
project(ArcShell NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs6)
include(KDECMakeSettings)

find_package(KF6Package REQUIRED)

add_subdirectory(arcshell)
