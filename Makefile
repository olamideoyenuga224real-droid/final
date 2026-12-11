CXX      = g++
CXXFLAGS = -std=c++17 -Wall -Wextra -g -Isrc -MMD -MP
TARGET   = library

LIB_SRC  = $(filter-out src/main.cpp,$(wildcard src/*.cpp))
LIB_OBJ  = $(LIB_SRC:src/%.cpp=build/%.o)

all: $(TARGET)

$(TARGET): build/main.o $(LIB_OBJ)
	$(CXX) $(CXXFLAGS) -o $@ $^

build/%.o: src/%.cpp | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/test_library: tests/test_library.cpp $(LIB_OBJ) | build
	$(CXX) $(CXXFLAGS) -o $@ $^

build:
	mkdir -p build

run: $(TARGET)
	./$(TARGET)

test: build/test_library
	./build/test_library

clean:
	rm -rf build $(TARGET)

reset-data:
	rm -f data/library.dat

-include $(wildcard build/*.d)
.PHONY: all run test clean reset-data
