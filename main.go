// redwire prototype entry point (the key-value store).
package main

import (
	"fmt"
	"os"
)

func main() {
	if len(os.Args) > 1 && os.Args[1] == "--version" {
		fmt.Println("redwire 0.1.0-proto")
		return
	}
	fmt.Println("redwire: prototype ready")
}
