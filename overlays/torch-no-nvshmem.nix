# torch-no-nvshmem
#
# nixpkgs' torch (2.14.x) enables NVSHMEM whenever CUDA is on
# (`withNvshmem ? cudaSupport && libnvshmem.meta.available`). NVSHMEM is a
# multi-GPU one-sided-communication library; esnixi is a single-GPU (RTX 5090)
# box, so it is unused at runtime, and building cudaPackages.libnvshmem from
# source compiles a ~784-target test/perftest suite that dwarfs torch itself.
#
# This was previously set inside overlays/vllm.nix's torch 2.13.0 override.
# With vLLM removed, the accel set uses nixpkgs' stock torch, so keep the
# same choice here for every python package set.
final: prev: {
  pythonPackagesExtensions = (prev.pythonPackagesExtensions or [ ]) ++ [
    (pyfinal: pyprev: {
      torch = pyprev.torch.override { withNvshmem = false; };
    })
  ];
}
