# Weight-split study cases, one executable per resolution.
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/high)
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/low)

# Sensitivity-scaling cases (dip, dpip, steep, weights) in this directory.
set(DRIVER_TYPE "topopt-user")
set(EXTRA_SOURCES
    ${CMAKE_CURRENT_SOURCE_DIR}/user.f90
)

build_example(${DRIVER_TYPE})
