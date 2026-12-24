#pragma once
#include <algorithm>
#include <atomic>
#include <godot_cpp/classes/worker_thread_pool.hpp>

namespace viscera {
// Each job owns its buffers. The caller shares the work and commits
// cross-page transfers in the original order once all jobs have joined.
template <class Function>
void process_pages(int count,int threshold,Function work) {
    if (count<threshold) {
        for (int i=0;i<count;++i) work(i);
        return;
    }
    auto *pool=godot::WorkerThreadPool::get_singleton();
    std::atomic<int> next{0};
    auto task=[&]() {
        for (;;) {
            int i=next.fetch_add(1,std::memory_order_relaxed);
            if (i>=count) break;
            work(i);
        }
    };
    auto job=[](void *data,uint32_t) {(*static_cast<decltype(task) *>(data))();};
    int jobs=std::clamp(count/8,1,4);
    auto id=pool->add_native_group_task(job,&task,jobs,jobs,true);
    task();
    if (id>=0) pool->wait_for_group_task_completion(id);
}
}
